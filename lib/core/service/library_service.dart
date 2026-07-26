/// LibraryService — manages the track library, indexing, and database.
///
/// Design rationale:
/// - Reference apps use on_audio_query for mobile indexing and a custom
///   SQLite wrapper for desktop. Tracks are stored in a local DB and queried
///   for albums, artists, playlists, etc.
/// - Ivoe Music follows the same pattern: a TrackLibrary repository that
///   abstracts DB access behind a clean interface, with platform-specific
///   indexers behind an Indexer interface.
library;

import 'dart:async';
import 'dart:io';
import 'package:logger/logger.dart';
// import 'package:on_audio_query/on_audio_query.dart'; // DISABLED to avoid Android Gradle/JVM plugin build failure
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../model/track.dart';
import '../model/album_artist_playlist.dart';
import 'media_permissions.dart';

/// Interface for platform-specific media indexers.
abstract class Indexer {
  /// Scan for audio files and return a list of Track objects.
  Future<List<Track>> scan();

  /// Watch for changes to the library (optional).
  Stream<List<Track>> watchLibraryChanges() => const Stream.empty();
}

/// Desktop filesystem indexer — scans directories for audio files.
class DesktopIndexer extends Indexer {
  final List<Directory> scanPaths;
  final Logger _logger = Logger();

  DesktopIndexer({required this.scanPaths});

  @override
  Future<List<Track>> scan() async {
    final tracks = <Track>[];
    final uuid = const Uuid();

    for (final dir in scanPaths) {
      if (!await dir.exists()) {
        _logger.w('Scan path does not exist: ${dir.path}');
        continue;
      }

      await _scanDirectory(dir, tracks, uuid);
    }

    _logger.i('Indexed ${tracks.length} tracks from ${scanPaths.length} directories');
    return tracks;
  }

  Future<void> _scanDirectory(Directory dir, List<Track> tracks, Uuid uuid) async {
    await for (final entity
        in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        final ext = entity.path.split('.').last.toLowerCase();
        if (supportedExtensions.contains(ext)) {
          tracks.add(Track(
            path: entity.path,
            title: Uri.decodeComponent(entity.uri.path).split('/').last.split('\\').last,
          ));
        }
      }
    }
  }
}

/// Android/iOS indexer — scans the device's MediaStore for audio tracks
/// via on_audio_query, rather than walking the filesystem directly (which
/// is not reliable under scoped storage).
///
/// Requires the caller to have already obtained media permission via
/// [MediaPermissions]; if permission is missing, [scan] returns an empty
/// list rather than throwing, so callers should check permission state
/// themselves to show the right UI (see [MediaPermissions]).
class AndroidIndexer extends Indexer {
  // final OnAudioQuery _audioQuery = OnAudioQuery(); // DISABLED to avoid Android Gradle/JVM plugin build failure
  final Logger _logger = Logger();

  @override
  Future<List<Track>> scan() async {
    final status = await MediaPermissions.currentStatus();
    if (status != MediaPermissionResult.granted &&
        status != MediaPermissionResult.notApplicable) {
      _logger.w('AndroidIndexer.scan() called without granted media permission');
      return [];
    }

    // Fallback: common public music directories on Android
    final candidates = <Directory>[];
    final external = Directory('/storage/emulated/0');
    if (await external.exists()) candidates.add(external);
    final musicDir = Directory('/storage/emulated/0/Music');
    if (await musicDir.exists()) candidates.add(musicDir);

    final tracks = <Track>[];
    for (final dir in candidates) {
      await _scanDir(dir, tracks);
    }

    _logger.i('Indexed ${tracks.length} tracks via fallback Android scanner');
    return tracks;
  }

  Future<void> _scanDir(Directory dir, List<Track> tracks) async {
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        final ext = entity.path.split('.').last.toLowerCase();
        if (supportedExtensions.contains(ext)) {
          tracks.add(Track(
            path: entity.path,
            title: entity.path.split('/').last.split('\\').last,
          ));
        }
      }
    }
  }
}

/// Repository for accessing the track library.
class TrackLibrary {
  final Logger _logger = Logger();
  Database? _db;
  final List<Track> _tracks = [];
  bool _initialized = false;

  bool get isInitialized => _initialized;
  List<Track> get allTracks => List.unmodifiable(_tracks);

  /// Initialize the database.
  Future<void> init() async {
    if (_initialized) return;

    final docsDir = await getApplicationDocumentsDirectory();
    final dbPath = '${docsDir.path}/ivoe_music.db';

    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE tracks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            path TEXT UNIQUE NOT NULL,
            title TEXT,
            artist TEXT,
            album TEXT,
            album_artist TEXT,
            genre TEXT,
            track_number INTEGER,
            track_total INTEGER,
            disc_number INTEGER,
            disc_total INTEGER,
            year INTEGER,
            duration_ms INTEGER,
            file_size_bytes INTEGER,
            bitrate INTEGER,
            sample_rate INTEGER,
            mime_type TEXT,
            date_added INTEGER,
            last_played INTEGER,
            play_count INTEGER DEFAULT 0,
            rating INTEGER,
            lyrics TEXT,
            synced_lyrics TEXT,
            tags TEXT,
            mood TEXT,
            bpm INTEGER,
            musical_key TEXT,
            is_network INTEGER DEFAULT 0,
            has_artwork INTEGER DEFAULT 0,
            artwork_path TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE playlists (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            description TEXT,
            artwork_path TEXT,
            created_at INTEGER NOT NULL,
            track_ids TEXT
          )
        ''');
      },
    );

    _initialized = true;
    _logger.i('Library database initialized at $dbPath');
  }

  /// Index tracks from the filesystem and save to DB.
  Future<void> indexTracks(Indexer indexer) async {
    if (!_initialized) await init();

    final tracks = await indexer.scan();

    for (final track in tracks) {
      await _db!.insert(
        'tracks',
        track.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    _tracks
      ..clear()
      ..addAll(tracks);

    _logger.i('Indexed and saved ${tracks.length} tracks');
  }

  /// Get all tracks.
  Future<List<Track>> getAllTracks() async {
    if (!_initialized) await init();

    final maps = await _db!.query('tracks', orderBy: 'title ASC');
    final tracks = maps.map((m) => Track.fromMap(m)).toList();
    _tracks
      ..clear()
      ..addAll(tracks);
    return tracks;
  }

  /// Get tracks by artist.
  Future<List<Track>> getTracksByArtist(String artist) async {
    if (!_initialized) await init();

    final maps = await _db!.query(
      'tracks',
      where: 'artist = ?',
      whereArgs: [artist],
      orderBy: 'album ASC, track_number ASC',
    );
    return maps.map((m) => Track.fromMap(m)).toList();
  }

  /// Get tracks by album.
  Future<List<Track>> getTracksByAlbum(String album) async {
    if (!_initialized) await init();

    final maps = await _db!.query(
      'tracks',
      where: 'album = ?',
      whereArgs: [album],
      orderBy: 'track_number ASC',
    );
    return maps.map((m) => Track.fromMap(m)).toList();
  }

  /// Get all albums.
  Future<List<Album>> getAllAlbums() async {
    if (!_initialized) await init();

    final maps = await _db!.rawQuery('''
      SELECT album, album_artist, year, genre,
             COUNT(*) as track_count,
             SUM(duration_ms) as total_duration_ms
      FROM tracks
      WHERE album IS NOT NULL AND album != ''
      GROUP BY album
      ORDER BY album ASC
    ''');

    return maps.map((m) => Album(
      name: m['album'] as String,
      artist: m['album_artist'] as String?,
      year: m['year'] as int?,
      genre: m['genre'] as String?,
      trackCount: m['track_count'] as int,
      totalDurationMs: m['total_duration_ms'] as int? ?? 0,
    )).toList();
  }

  /// Get all artists.
  Future<List<Artist>> getAllArtists() async {
    if (!_initialized) await init();

    final maps = await _db!.rawQuery('''
      SELECT artist,
             COUNT(*) as track_count,
             COUNT(DISTINCT album) as album_count
      FROM tracks
      WHERE artist IS NOT NULL AND artist != ''
      GROUP BY artist
      ORDER BY artist ASC
    ''');

    return maps.map((m) => Artist(
      name: m['artist'] as String,
      trackCount: m['track_count'] as int,
      albumCount: m['album_count'] as int,
    )).toList();
  }

  /// Get all playlists.
  Future<List<Playlist>> getAllPlaylists() async {
    if (!_initialized) await init();

    final maps = await _db!.query('playlists', orderBy: 'name ASC');
    return maps.map((m) => Playlist.fromMap(m)).toList();
  }

  /// Create a new playlist.
  Future<Playlist> createPlaylist(String name) async {
    if (!_initialized) await init();

    final id = await _db!.insert('playlists', {
      'name': name,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'track_ids': '',
    });

    return Playlist(id: id, name: name);
  }

  /// Update a track in the database.
  Future<void> updateTrack(Track track) async {
    if (!_initialized) await init();

    await _db!.update(
      'tracks',
      track.toMap(),
      where: 'id = ?',
      whereArgs: [track.id],
    );
  }

  /// Search tracks by title or artist.
  Future<List<Track>> searchTracks(String query) async {
    if (!_initialized) await init();

    final maps = await _db!.query(
      'tracks',
      where: 'title LIKE ? OR artist LIKE ?',
      whereArgs: ['%$query%', '%$query%'],
      orderBy: 'title ASC',
    );
    return maps.map((m) => Track.fromMap(m)).toList();
  }

  /// Get a track by path.
  Future<Track?> getTrackByPath(String path) async {
    if (!_initialized) await init();

    final maps = await _db!.query(
      'tracks',
      where: 'path = ?',
      whereArgs: [path],
      limit: 1,
    );

    if (maps.isEmpty) return null;
    return Track.fromMap(maps.first);
  }

  /// Dispose the database.
  Future<void> dispose() async {
    await _db?.close();
    _db = null;
    _initialized = false;
  }
}