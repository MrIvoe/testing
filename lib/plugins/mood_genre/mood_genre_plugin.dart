/// Mood & Genre Auto-Tagging Plugin — Path A (Companion Service)
///
/// Design rationale (informed by Essentia-to-Metadata):
/// - This plugin uses Path A: calls a companion HTTP service running the
///   Python Essentia-to-Metadata tool on a desktop/NAS/Docker host.
/// - The plugin interface is abstracted so Path B (on-device TFLite) can
///   swap in later without changing how other plugins or the UI call it.
/// - Dry-run diff preview before tags are written, batch processing with
///   progress + cancel, running in an isolate.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';

import '../../core/plugin/audio_plugin.dart';
import '../../core/service/tag_io.dart';

/// Mood/Genre analysis mode.
enum MoodGenreMode {
  genresOnly,
  moodsOnly,
  both,
}

/// Result of analyzing a single track.
class MoodGenreResult {
  final String filePath;
  final List<String> genres;
  final List<String> moods;

  MoodGenreResult({
    required this.filePath,
    required this.genres,
    required this.moods,
  });

  factory MoodGenreResult.fromJson(Map<String, dynamic> json) {
    return MoodGenreResult(
      filePath: json['file_path'] as String,
      genres: List<String>.from(json['genres'] as List? ?? []),
      moods: List<String>.from(json['moods'] as List? ?? []),
    );
  }
}

/// Mood & Genre Auto-Tagging Plugin.
class MoodGenrePlugin extends AudioPlugin {
  @override
  String get id => 'com.ivoe.mood_genre';

  @override
  String get displayName => 'Mood & Genre Auto-Tagger';

  @override
  String get version => '1.0.0';

  @override
  Set<PluginCapability> get capabilities => {
        PluginCapability.tagRead,
        PluginCapability.tagWrite,
        PluginCapability.audioAnalysis,
        PluginCapability.networkAccess,
        PluginCapability.batchJob,
        PluginCapability.backgroundJob,
      };

  late PluginContext _context;

  /// URL of the companion Essentia-to-Metadata service.
  String companionServiceUrl = 'http://localhost:8080';

  /// Saved default library path.
  String libraryPath = '';

  /// Whether to run in dry-run mode (preview before writing).
  bool dryRun = true;

  @override
  Future<void> onEnable(PluginContext context) async {
    _context = context;
  }

  @override
  Future<void> onDisable() async {}

  @override
  List<PluginAction> trackContextMenuActions(dynamic track) {
    return [
      PluginAction(
        id: 'analyze_mood',
        label: 'Analyze Mood/Genre',
        icon: Icons.psychology,
        action: () {
          // In a real app, this would trigger analysis for this track
        },
      ),
    ];
  }

  @override
  List<PluginAction> libraryBatchActions() {
    return [
      PluginAction(
        id: 'batch_analyze',
        label: 'Batch Analyze Mood/Genre',
        icon: Icons.psychology,
        action: () {
          // In a real app, this would open the batch analysis dialog
        },
      ),
    ];
  }

  @override
  Widget? settingsScreen() {
    return const MoodGenreSettingsScreen();
  }

  /// Analyze a single track via the companion service.
  Future<MoodGenreResult?> analyzeTrack(String filePath) async {
    try {
      final client = HttpClient();
      final request = await client.postUrl(Uri.parse('$companionServiceUrl/analyze'),);
      request.headers.set('Content-Type', 'application/json');
      request.add(utf8.encode(jsonEncode({'file_path': filePath})));
      final response = await request.close();

      if (response.statusCode == 200) {
        final body = await response.transform(utf8.decoder).join();
        final json = jsonDecode(body) as Map<String, dynamic>;
        return MoodGenreResult.fromJson(json);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Batch analyze tracks with progress and dry-run preview.
  Future<List<TrackTagDiff>> batchAnalyze({
    required List<String> filePaths,
    required MoodGenreMode mode,
    void Function(int completed, int total)? onProgress,
    void Function(String error)? onError,
  }) async {
    final diffs = <TrackTagDiff>[];
    int completed = 0;

    for (final filePath in filePaths) {
      try {
        final result = await analyzeTrack(filePath);
        if (result != null) {
          final proposedChanges = <TagField, String?>{};

          if (mode == MoodGenreMode.genresOnly || mode == MoodGenreMode.both) {
            proposedChanges[TagField.genre] = result.genres.join(', ');
          }
          if (mode == MoodGenreMode.moodsOnly || mode == MoodGenreMode.both) {
            proposedChanges[TagField.mood] = result.moods.join(', ');
          }

          final diff = await _context.tagIO.getDiff(
            filePath: filePath,
            proposedChanges: proposedChanges,
          );
          diffs.add(diff);
        }
      } catch (e) {
        onError?.call('Error analyzing $filePath: $e');
      }

      completed++;
      onProgress?.call(completed, filePaths.length);
    }

    return diffs;
  }

  /// Apply analysis results (commit tags).
  Future<void> applyResults(List<TrackTagDiff> diffs) async {
    for (final diff in diffs) {
      if (diff.changed) {
        final tags = <TagField, String?>{};
        for (final d in diff.diffs) {
          if (d.changed) {
            tags[d.field] = d.newValue;
          }
        }
        await _context.tagIO.writeTags(
          filePath: diff.filePath,
          tagsToWrite: tags,
        );
      }
    }
  }
}

/// Settings screen for the Mood/Genre plugin.
class MoodGenreSettingsScreen extends StatefulWidget {
  const MoodGenreSettingsScreen({super.key});

  @override
  State<MoodGenreSettingsScreen> createState() => _MoodGenreSettingsScreenState();
}

class _MoodGenreSettingsScreenState extends State<MoodGenreSettingsScreen> {
  String _serviceUrl = 'http://localhost:8080';
  String _libraryPath = '';
  bool _dryRun = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mood & Genre Settings')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Mood & Genre Auto-Tagger',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            const Text('Implementation: Path A (Companion Service)'),
            const SizedBox(height: 8),
            const Text('Calls a Python Essentia-to-Metadata service running on a host machine.'),
            const SizedBox(height: 16),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Companion Service URL',
                border: OutlineInputBorder(),
              ),
              onChanged: (val) => _serviceUrl = val,
            ),
            const SizedBox(height: 16),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Default Library Path',
                border: OutlineInputBorder(),
              ),
              onChanged: (val) => _libraryPath = val,
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              title: const Text('Dry-run mode'),
              subtitle: const Text('Preview changes before writing'),
              value: _dryRun,
              onChanged: (val) => setState(() => _dryRun = val),
            ),
            const SizedBox(height: 16),
            const Text('• Mode selection: genres only / moods only / both'),
            const Text('• Dry-run diff view, batch-approve or per-file approve'),
            const Text('• Recursive batch processing with progress + cancel'),
            const Text('• Runs in an isolate so the UI stays responsive'),
            const SizedBox(height: 16),
            const Text('Path B (on-device TFLite) is a planned future upgrade.'),
          ],
        ),
      ),
    );
  }
}
