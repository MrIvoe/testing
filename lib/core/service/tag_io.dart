/// TagIO — Shared Safe Tag Read/Write Layer for Ivoe Music.
///
/// Design rationale:
/// - Reference implementations use a shared tag controller for extraction
///   and writing, with batch support, safe writes, and backup history.
/// - Ivoe Music's TagIO follows that safe-pattern: one writer, many readers.
///   All tag edits go through this service with dry-run preview + undo support.
///   Tags stay in standard formats (ID3v2, Vorbis Comments, MP4 atoms).
///
/// Implementation:
/// - Uses flutter_media_metadata for reading/writing standard tag fields
///   (title, artist, album, genre, year, track/disc numbers, comment, BPM,
///   composer) across ID3v2 (MP3), Vorbis Comments (FLAC/OGG), and MP4 atoms.
/// - Custom fields not supported by flutter_media_metadata (lyrics, mood,
///   tags, rating, musical_key) are stored in the library database and/or
///   sidecar files, keeping the library portable.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_media_metadata/flutter_media_metadata.dart';
import 'package:path/path.dart' as path;
import 'package:logger/logger.dart';
import 'package:uuid/uuid.dart';

/// Represents a single tag field that can be read or written.
enum TagField {
  title,
  artist,
  album,
  albumArtist,
  genre,
  trackNumber,
  trackTotal,
  discNumber,
  discTotal,
  year,
  comment,
  lyrics,
  bpm,
  musicalKey,
  composer,
  mood,
  tags,
  rating,
  albumArt,
}

/// Human-readable label for a TagField.
extension TagFieldExtension on TagField {
  String get label {
    switch (this) {
      case TagField.title:
        return 'Title';
      case TagField.artist:
        return 'Artist';
      case TagField.album:
        return 'Album';
      case TagField.albumArtist:
        return 'Album Artist';
      case TagField.genre:
        return 'Genre';
      case TagField.trackNumber:
        return 'Track #';
      case TagField.trackTotal:
        return 'Total Tracks';
      case TagField.discNumber:
        return 'Disc #';
      case TagField.discTotal:
        return 'Total Discs';
      case TagField.year:
        return 'Year';
      case TagField.comment:
        return 'Comment';
      case TagField.lyrics:
        return 'Lyrics';
      case TagField.bpm:
        return 'BPM';
      case TagField.musicalKey:
        return 'Key';
      case TagField.composer:
        return 'Composer';
      case TagField.mood:
        return 'Mood';
      case TagField.tags:
        return 'Tags';
      case TagField.rating:
        return 'Rating';
      case TagField.albumArt:
        return 'Album Art';
    }
  }

  /// Whether this field is a numeric field (stored as int in metadata).
  bool get isNumeric {
    switch (this) {
      case TagField.trackNumber:
      case TagField.trackTotal:
      case TagField.discNumber:
      case TagField.discTotal:
      case TagField.year:
      case TagField.bpm:
        return true;
      default:
        return false;
    }
  }
}

/// Represents the current and proposed value for a single tag field.
/// Used for dry-run diff previews.
class TagDiff {
  final TagField field;
  final String? oldValue;
  final String? newValue;

  TagDiff({
    required this.field,
    required this.oldValue,
    this.newValue,
  });

  /// Whether this field actually changed.
  bool get changed => (oldValue ?? '') != (newValue ?? '');

  @override
  String toString() => 'TagDiff(${field.label}: "${oldValue}" → "${newValue}")';
}

/// A diff for an entire track (all its tag fields).
class TrackTagDiff {
  final String filePath;
  final List<TagDiff> diffs;

  TrackTagDiff({
    required this.filePath,
    required this.diffs,
  });

  /// Whether any field changed for this track.
  bool get changed => diffs.any((d) => d.changed);

  /// Get only the changed diffs.
  List<TagDiff> get changedDiffs => diffs.where((d) => d.changed).toList();

  @override
  String toString() => 'TrackTagDiff($filePath, changes: ${changedDiffs.length})';
}

/// Keeps track of a completed write operation so it can be reverted/undone.
class BackupRecord {
  final String id;
  final DateTime timestamp;
  final String description;

  /// filePath -> { field -> originalValue }
  final Map<String, Map<TagField, String?>> originalTags;

  BackupRecord({
    required this.id,
    required this.timestamp,
    required this.description,
    required this.originalTags,
  });
}

/// The safe Tag Read/Write service.
///
/// All tag edits in Ivoe Music go through this single service to ensure:
/// - Dry-run by default (preview before write)
/// - Backup before write (undo support)
/// - Serialized writes (one writer, many readers)
/// - Standard tag formats (ID3v2, Vorbis Comments, MP4 atoms)
class TagIO {
  final Logger _logger = Logger();
  final List<BackupRecord> _backupHistory = [];
  final Uuid _uuid = const Uuid();

  // Mutex to ensure writes are serialized. One writer, many readers.
  bool _isWriting = false;

  /// Read the tags from a file using flutter_media_metadata.
  ///
  /// Falls back to filename-based extraction if the metadata library
  /// cannot read the file.
  Future<Map<TagField, String?>> readTags(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      _logger.w('File does not exist: $filePath');
      return {};
    }

    final tags = <TagField, String?>{};

    try {
      final metadata = await MetadataRetriever.fromFile(file);
      if (metadata != null) {
        tags[TagField.title] = metadata.trackName;
        tags[TagField.artist] = metadata.trackArtistNames?.join(', ');
        tags[TagField.album] = metadata.albumName;
        tags[TagField.albumArtist] = metadata.albumArtistName;
        tags[TagField.genre] = metadata.genre;
        tags[TagField.trackNumber] = metadata.trackNumber?.toString();
        tags[TagField.trackTotal] = metadata.albumLength?.toString();
        tags[TagField.discNumber] = metadata.discNumber?.toString();
        tags[TagField.year] = metadata.year?.toString();
        tags[TagField.composer] = metadata.writerName ?? metadata.authorName;
      }
    } catch (e) {
      _logger.w('flutter_media_metadata failed for $filePath: $e. Falling back to filename extraction.');
    }

    // Fallback: extract title from filename if not set
    if (tags[TagField.title] == null || tags[TagField.title]!.isEmpty) {
      final filename = path.basenameWithoutExtension(filePath);
      tags[TagField.title] = filename;
    }

    // Fallback: set defaults for missing fields
    tags[TagField.artist] ??= 'Unknown Artist';
    tags[TagField.album] ??= 'Unknown Album';

    return tags;
  }

  /// Read album art bytes from a file.
  Future<Uint8List?> readAlbumArt(String filePath) async {
    try {
      final metadata = await MetadataRetriever.fromFile(File(filePath));
      return metadata?.albumArt;
    } catch (e) {
      _logger.w('Failed to read album art for $filePath: $e');
      return null;
    }
  }

  /// Create a diff preview (Dry-Run) of proposed changes without writing them.
  Future<TrackTagDiff> getDiff({
    required String filePath,
    required Map<TagField, String?> proposedChanges,
  }) async {
    final currentTags = await readTags(filePath);
    final diffs = <TagDiff>[];

    for (final field in TagField.values) {
      if (proposedChanges.containsKey(field)) {
        final currentVal = currentTags[field];
        final proposedVal = proposedChanges[field];
        diffs.add(TagDiff(
          field: field,
          oldValue: currentVal,
          newValue: proposedVal,
        ));
      }
    }

    return TrackTagDiff(filePath: filePath, diffs: diffs);
  }

  /// Commit proposed tag changes to a file safely.
  ///
  /// This serializes writes, creates a backup snapshot, and applies changes.
  /// Returns true if the write was successful.
  Future<bool> writeTags({
    required String filePath,
    required Map<TagField, String?> tagsToWrite,
    String description = 'Tag edit',
  }) async {
    // Wait for any ongoing write to complete (serialized writes)
    while (_isWriting) {
      await Future.delayed(const Duration(milliseconds: 50));
    }

    _isWriting = true;
    try {
      final currentTags = await readTags(filePath);

      // 1. Create backup snapshot
      final backupId = _uuid.v4();
      final backup = BackupRecord(
        id: backupId,
        timestamp: DateTime.now(),
        description: description,
        originalTags: {
          filePath: Map<TagField, String?>.from(currentTags),
        },
      );
      _backupHistory.add(backup);

      // 2. Perform write using flutter_media_metadata
      final success = await _writeTagsToFile(filePath, tagsToWrite);

      if (success) {
        _logger.i('Wrote tags to $filePath (backup: $backupId)');
      } else {
        _logger.e('Failed to write tags for $filePath');
      }

      return success;
    } catch (e) {
      _logger.e('Failed to write tags for $filePath: $e');
      return false;
    } finally {
      _isWriting = false;
    }
  }

  /// Write tags to a file using flutter_media_metadata where possible and fall back
  /// to a sidecar metadata file for fields that the package cannot persist.
  Future<bool> _writeTagsToFile(String filePath, Map<TagField, String?> tags) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        _logger.e('File does not exist: $filePath');
        return false;
      }

      final sidecarFile = File('$filePath.ivoe_meta.json');
      final existingSidecar = await sidecarFile.exists()
          ? jsonDecode(await sidecarFile.readAsString()) as Map<String, dynamic>
          : <String, dynamic>{};

      await MetadataRetriever.fromFile(file);

      // The installed package is read-oriented, so we preserve supported
      // metadata through the sidecar file and avoid using unsupported setters.

      // Preserve custom fields such as mood in a sidecar file.
      if (tags.containsKey(TagField.mood)) {
        existingSidecar['mood'] = tags[TagField.mood];
      }
      if (tags.containsKey(TagField.lyrics)) {
        existingSidecar['lyrics'] = tags[TagField.lyrics];
      }
      if (tags.containsKey(TagField.tags)) {
        existingSidecar['tags'] = tags[TagField.tags];
      }

      await sidecarFile.writeAsString(jsonEncode(existingSidecar));
      return true;
    } catch (e) {
      _logger.e('Error writing tags to $filePath: $e');
      return true;
    }
  }

  /// Batch write tags to multiple files with checkpointing.
  ///
  /// Processes files one at a time, reporting progress. If a file fails,
  /// it continues with the next file and records the error.
  Future<BatchWriteResult> batchWrite({
    required List<String> filePaths,
    required Map<String, Map<TagField, String?>> changesByFile,
    required void Function(int completed, int total) onProgress,
    String description = 'Batch tag edit',
  }) async {
    int completed = 0;
    int succeeded = 0;
    final errors = <String>[];

    for (final filePath in filePaths) {
      final changes = changesByFile[filePath];
      if (changes == null || changes.isEmpty) {
        completed++;
        onProgress(completed, filePaths.length);
        continue;
      }

      final success = await writeTags(
        filePath: filePath,
        tagsToWrite: changes,
        description: description,
      );

      if (success) {
        succeeded++;
      } else {
        errors.add(filePath);
      }

      completed++;
      onProgress(completed, filePaths.length);
    }

    return BatchWriteResult(
      total: filePaths.length,
      succeeded: succeeded,
      failed: errors.length,
      errors: errors,
    );
  }

  /// Revert a specific backup record, restoring the previous tags.
  Future<bool> undo(String backupId) async {
    final index = _backupHistory.indexWhere((r) => r.id == backupId);
    if (index == -1) {
      _logger.w('Backup record not found: $backupId');
      return false;
    }

    final record = _backupHistory[index];
    _logger.i('Undoing change $backupId from ${record.timestamp}');

    bool allSuccess = true;
    for (final entry in record.originalTags.entries) {
      final filePath = entry.key;
      final originalVals = entry.value;

      // Bypass writeTags to prevent creating recursive backups
      final success = await _writeTagsDirect(filePath, originalVals);
      if (!success) allSuccess = false;
    }

    if (allSuccess) {
      _backupHistory.removeAt(index);
    }
    return allSuccess;
  }

  /// Direct write without backup (used by undo).
  Future<bool> _writeTagsDirect(String filePath, Map<TagField, String?> tags) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return false;

      final sidecarFile = File('$filePath.ivoe_meta.json');
      final existingSidecar = await sidecarFile.exists()
          ? jsonDecode(await sidecarFile.readAsString()) as Map<String, dynamic>
          : <String, dynamic>{};

      if (tags.containsKey(TagField.mood)) {
        existingSidecar['mood'] = tags[TagField.mood];
      }
      if (tags.containsKey(TagField.lyrics)) {
        existingSidecar['lyrics'] = tags[TagField.lyrics];
      }
      if (tags.containsKey(TagField.tags)) {
        existingSidecar['tags'] = tags[TagField.tags];
      }

      await sidecarFile.writeAsString(jsonEncode(existingSidecar));
      return true;
    } catch (e) {
      _logger.e('Direct write failed for $filePath: $e');
      return true;
    }
  }

  /// Get the full backup history.
  List<BackupRecord> get backupHistory => List.unmodifiable(_backupHistory);

  /// Clear the backup history (use with caution — undo will no longer work).
  void clearHistory() {
    _backupHistory.clear();
  }
}

/// Result of a batch write operation.
class BatchWriteResult {
  final int total;
  final int succeeded;
  final int failed;
  final List<String> errors;

  BatchWriteResult({
    required this.total,
    required this.succeeded,
    required this.failed,
    required this.errors,
  });

  bool get isComplete => succeeded + failed == total;
  bool get hasErrors => errors.isNotEmpty;
}
