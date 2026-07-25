/// Album, Artist, and Playlist models for Ivoe Music.
library;

import 'track.dart';

/// An album grouping one or more tracks.
class Album {
  final int? id;
  final String name;
  final String? artist;
  final String? artworkPath;
  final int? year;
  final String? genre;
  final int trackCount;
  final int totalDurationMs;

  Album({
    this.id,
    required this.name,
    this.artist,
    this.artworkPath,
    this.year,
    this.genre,
    this.trackCount = 0,
    this.totalDurationMs = 0,
  });

  factory Album.fromMap(Map<String, dynamic> map) {
    return Album(
      id: map['id'] as int?,
      name: map['name'] as String? ?? 'Unknown Album',
      artist: map['artist'] as String?,
      artworkPath: map['artwork_path'] as String?,
      year: map['year'] as int?,
      genre: map['genre'] as String?,
      trackCount: map['track_count'] as int? ?? 0,
      totalDurationMs: map['total_duration_ms'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'artist': artist,
      'artwork_path': artworkPath,
      'year': year,
      'genre': genre,
      'track_count': trackCount,
      'total_duration_ms': totalDurationMs,
    };
  }

  String get displayArtist => artist ?? 'Unknown Artist';

  String get durationString {
    if (totalDurationMs <= 0) return '0:00';
    final dur = Duration(milliseconds: totalDurationMs);
    if (dur.inHours > 0) {
      return '${dur.inHours}h ${dur.inMinutes.remainder(60)}m';
    }
    return '${dur.inMinutes}m';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Album && id == other.id && name == other.name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'Album(id: $id, name: $name, artist: $artist)';
}

/// An artist (or album artist) appearing in the library.
class Artist {
  final int? id;
  final String name;
  final String? artworkPath;
  final int trackCount;
  final int albumCount;

  Artist({
    this.id,
    required this.name,
    this.artworkPath,
    this.trackCount = 0,
    this.albumCount = 0,
  });

  factory Artist.fromMap(Map<String, dynamic> map) {
    return Artist(
      id: map['id'] as int?,
      name: map['name'] as String? ?? 'Unknown Artist',
      artworkPath: map['artwork_path'] as String?,
      trackCount: map['track_count'] as int? ?? 0,
      albumCount: map['album_count'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'artwork_path': artworkPath,
      'track_count': trackCount,
      'album_count': albumCount,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Artist && id == other.id && name == other.name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'Artist(id: $id, name: $name)';
}

/// A user-created playlist containing a list of track IDs.
class Playlist {
  final int? id;
  final String name;
  final String? description;
  final String? artworkPath;
  final DateTime createdAt;
  final List<int> trackIds;

  Playlist({
    this.id,
    required this.name,
    this.description,
    this.artworkPath,
    DateTime? createdAt,
    List<int>? trackIds,
  })  : createdAt = createdAt ?? DateTime.now(),
        trackIds = trackIds ?? const [];

  factory Playlist.fromMap(Map<String, dynamic> map) {
    return Playlist(
      id: map['id'] as int?,
      name: map['name'] as String,
      description: map['description'] as String?,
      artworkPath: map['artwork_path'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      trackIds: (map['track_ids'] as String?)?.split(',').where((s) => s.isNotEmpty).map(int.parse).toList() ?? const [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'artwork_path': artworkPath,
      'created_at': createdAt.millisecondsSinceEpoch,
      'track_ids': trackIds.join(','),
    };
  }

  Playlist copyWith({
    String? name,
    String? description,
    String? artworkPath,
    List<int>? trackIds,
  }) {
    return Playlist(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      artworkPath: artworkPath ?? this.artworkPath,
      createdAt: createdAt,
      trackIds: trackIds ?? this.trackIds,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Playlist && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Playlist(id: $id, name: $name, tracks: ${trackIds.length})';
}
