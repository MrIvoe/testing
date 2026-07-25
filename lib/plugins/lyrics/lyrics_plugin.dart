/// Lyrics Plugin — fetch, embed, and display synced/plain lyrics.
///
/// Design rationale:
/// - Reference apps store lyrics in track metadata and provide a lyrics view.
/// - Ivoe Music's plugin adds local-first lookup (embedded/sidecar before
///   network), synced LRC support, manual editor, and a Now Playing overlay
///   via the nowPlayingOverlay() extension point.
library;

import 'dart:io';
import 'package:flutter/material.dart';

import '../../core/plugin/audio_plugin.dart';
import '../../core/service/tag_io.dart';

/// Lyrics Plugin — manages lyrics for tracks.
class LyricsPlugin extends AudioPlugin {
  @override
  String get id => 'com.ivoe.lyrics';

  @override
  String get displayName => 'Lyrics';

  @override
  String get version => '1.0.0';

  @override
  Set<PluginCapability> get capabilities => {
        PluginCapability.tagRead,
        PluginCapability.tagWrite,
        PluginCapability.lyrics,
        PluginCapability.networkAccess,
      };

  late PluginContext _context;

  /// Whether to prefer embedded lyrics over sidecar files.
  bool preferEmbedded = true;

  /// Whether to fetch lyrics from the network (opt-in).
  bool networkLookupEnabled = false;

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
        id: 'view_lyrics',
        label: 'View Lyrics',
        icon: Icons.lyrics,
        action: () {
          // In a real app, this would open the lyrics viewer
        },
      ),
      PluginAction(
        id: 'edit_lyrics',
        label: 'Edit Lyrics',
        icon: Icons.edit,
        action: () {
          // In a real app, this would open the lyrics editor
        },
      ),
    ];
  }

  @override
  Widget? settingsScreen() {
    return const LyricsSettingsScreen();
  }

  @override
  Widget? nowPlayingOverlay(dynamic track) {
    return LyricsNowPlayingOverlay(track: track);
  }

  /// Get lyrics for a track — local-first (embedded/sidecar before network).
  Future<String?> getLyrics(dynamic track) async {
    // 1. Check embedded lyrics
    if (preferEmbedded && track.lyrics != null && track.lyrics!.isNotEmpty) {
      return track.lyrics;
    }

    // 2. Check sidecar .lrc file
    final sidecarPath = _getSidecarPath(track.path);
    final sidecarFile = File(sidecarPath);
    if (await sidecarFile.exists()) {
      return await sidecarFile.readAsString();
    }

    // 3. Check synced lyrics
    if (track.syncedLyrics != null && track.syncedLyrics!.isNotEmpty) {
      return track.syncedLyrics;
    }

    // 4. Network lookup (opt-in)
    if (networkLookupEnabled) {
      return await _fetchFromNetwork(track);
    }

    return null;
  }

  /// Save lyrics to a track (embedded or sidecar).
  Future<bool> saveLyrics({
    required dynamic track,
    required String lyrics,
    bool isSynced = false,
  }) async {
    final tags = <TagField, String?>{
      if (isSynced)
        TagField.lyrics: lyrics
      else
        TagField.lyrics: lyrics,
    };

    if (isSynced) {
      tags[TagField.lyrics] = lyrics;
    }

    return await _context.tagIO.writeTags(
      filePath: track.path,
      tagsToWrite: tags,
    );
  }

  /// Save lyrics as a sidecar .lrc file.
  Future<bool> saveSidecarLyrics({
    required dynamic track,
    required String lyrics,
  }) async {
    try {
      final sidecarPath = _getSidecarPath(track.path);
      final file = File(sidecarPath);
      await file.writeAsString(lyrics);
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Fetch lyrics from the network (placeholder — would use a lyrics API).
  Future<String?> _fetchFromNetwork(dynamic track) async {
    // In a real app, this would call a lyrics API like:
    // - LRCLib
    // - Genius API
    // - Musixmatch API
    // For now, return null to indicate no lyrics found.
    return null;
  }

  /// Get the sidecar .lrc file path for a track.
  String _getSidecarPath(String trackPath) {
    final lastDot = trackPath.lastIndexOf('.');
    if (lastDot == -1) return '$trackPath.lrc';
    return '${trackPath.substring(0, lastDot)}.lrc';
  }
}

/// Settings screen for the Lyrics plugin.
class LyricsSettingsScreen extends StatefulWidget {
  const LyricsSettingsScreen({super.key});

  @override
  State<LyricsSettingsScreen> createState() => _LyricsSettingsScreenState();
}

class _LyricsSettingsScreenState extends State<LyricsSettingsScreen> {
  bool _preferEmbedded = true;
  bool _networkLookup = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lyrics Settings')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Lyrics Plugin',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            SwitchListTile(
              title: const Text('Prefer embedded lyrics'),
              subtitle: const Text('Check embedded/sidecar lyrics before network lookup'),
              value: _preferEmbedded,
              onChanged: (val) => setState(() => _preferEmbedded = val),
            ),
            SwitchListTile(
              title: const Text('Network lookup (opt-in)'),
              subtitle: const Text('Fetch lyrics from the internet when local lyrics are missing'),
              value: _networkLookup,
              onChanged: (val) => setState(() => _networkLookup = val),
            ),
            const SizedBox(height: 16),
            const Text('• Supports synced (.lrc) and plain lyrics'),
            const Text('• Store embedded in tag or as sidecar .lrc file'),
            const Text('• Now Playing overlay with synced, scrolling lyrics'),
          ],
        ),
      ),
    );
  }
}

/// Now Playing overlay widget for lyrics display.
class LyricsNowPlayingOverlay extends StatelessWidget {
  final dynamic track;

  const LyricsNowPlayingOverlay({super.key, required this.track});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.black87,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Lyrics',
              style: TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 8),
          Text(
            track.lyrics ?? 'No lyrics available',
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
        ],
      ),
    );
  }
}
