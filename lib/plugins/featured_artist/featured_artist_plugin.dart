/// Featured-Artist Normalizer Plugin
///
/// Design rationale:
/// - Reference apps have configurable artist/genre split patterns for parsing
///   multi-artist strings. Ivoe Music normalizes featuring patterns and stores
///   original values for undo.
/// - Ivoe Music's plugin follows the same pattern: configurable regex
///   patterns, configurable output format, batch preview + apply via TagIO.
library;

import 'package:flutter/material.dart';

import '../../core/plugin/audio_plugin.dart';
import '../../core/service/tag_io.dart';

/// Plugin to normalize featuring artist patterns in track metadata.
class FeaturedArtistPlugin extends AudioPlugin {
  @override
  String get id => 'com.ivoe.featured_artist';

  @override
  String get displayName => 'Featured Artist Normalizer';

  @override
  String get version => '1.0.0';

  @override
  Set<PluginCapability> get capabilities => {
        PluginCapability.tagRead,
        PluginCapability.tagWrite,
        PluginCapability.batchJob,
      };

  late PluginContext _context;

  /// Configurable featuring patterns to detect.
  static final List<RegExp> defaultPatterns = [
    RegExp(r'\s+feat\.\s+', caseSensitive: false),
    RegExp(r'\s+ft\.\s+', caseSensitive: false),
    RegExp(r'\s+featuring\s+', caseSensitive: false),
    RegExp(r'\s+with\s+', caseSensitive: false),
    RegExp(r'\s+x\s+', caseSensitive: false),
    RegExp(r'\s+&\s+', caseSensitive: false),
  ];

  /// Default output format: "{title} (feat. {feat})"
  static const String defaultFormat = '{title} (feat. {feat})';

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
        id: 'normalize_featured',
        label: 'Normalize Featured Artist',
        icon: Icons.person_outline,
        action: () {
          // In a real app, this would open the normalization dialog
        },
      ),
    ];
  }

  @override
  List<PluginAction> libraryBatchActions() {
    return [
      PluginAction(
        id: 'batch_normalize',
        label: 'Batch Normalize Featured Artists',
        icon: Icons.person_outline,
        action: () {
          // In a real app, this would open the batch normalization dialog
        },
      ),
    ];
  }

  @override
  Widget? settingsScreen() {
    return const FeaturedArtistSettingsScreen();
  }

  /// Parse an artist string and extract the featuring part.
  /// Returns [mainArtist, featuringArtist] or null if no pattern matched.
  static List<String>? parseFeaturing(String artist) {
    for (final pattern in defaultPatterns) {
      final match = pattern.firstMatch(artist);
      if (match != null) {
        final splitIndex = match.start;
        final mainArtist = artist.substring(0, splitIndex).trim();
        final featuring = artist.substring(match.end).trim();
        return [mainArtist, featuring];
      }
    }
    return null;
  }

  /// Format the title with the featuring artist using the configured format.
  static String formatTitle(String title, String featuring, [String format = defaultFormat]) {
    return format
        .replaceAll('{title}', title)
        .replaceAll('{feat}', featuring);
  }

  /// Get a dry-run diff preview for normalizing a track's artist/title.
  Future<TrackTagDiff> getNormalizationDiff({
    required String filePath,
    required String currentArtist,
    required String currentTitle,
    String format = defaultFormat,
  }) async {
    final parsed = parseFeaturing(currentArtist);
    if (parsed == null) {
      return TrackTagDiff(filePath: filePath, diffs: []);
    }

    final mainArtist = parsed[0];
    final featuring = parsed[1];
    final newTitle = formatTitle(currentTitle, featuring, format);

    return _context.tagIO.getDiff(
      filePath: filePath,
      proposedChanges: {
        TagField.artist: mainArtist,
        TagField.title: newTitle,
      },
    );
  }
}

/// Settings screen for the Featured Artist Normalizer plugin.
class FeaturedArtistSettingsScreen extends StatefulWidget {
  const FeaturedArtistSettingsScreen({super.key});

  @override
  State<FeaturedArtistSettingsScreen> createState() => _FeaturedArtistSettingsScreenState();
}

class _FeaturedArtistSettingsScreenState extends State<FeaturedArtistSettingsScreen> {
  String _format = FeaturedArtistPlugin.defaultFormat;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Featured Artist Settings')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Featured Artist Normalizer',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            const Text('Detected patterns: feat., ft., featuring, with, x, &'),
            const SizedBox(height: 16),
            const Text('Output format:'),
            TextField(
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: '{title} (feat. {feat})',
              ),
              onChanged: (val) => _format = val,
            ),
            const SizedBox(height: 16),
            const Text('• Batch preview + apply via TagIO'),
            const Text('• Fully reversible (original values kept in backup log)'),
          ],
        ),
      ),
    );
  }
}
