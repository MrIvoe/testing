/// Core plugin interface for Ivoe Music.
/// Every feature (lyrics, tag editor, mood tagger, etc.) implements this
/// common interface and is toggled on/off at runtime from Settings.
library;

import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:logger/logger.dart';

import '../service/batch_job_scheduler.dart';
import '../service/library_service.dart';
import '../service/tag_io.dart';

/// What a plugin is allowed to do. Declared up front so the user knows
/// what a plugin can touch before enabling it.
enum PluginCapability {
  tagRead,
  tagWrite,
  lyrics,
  audioAnalysis,
  fileRename,
  batchJob,
  networkAccess,
  backgroundJob,
}

/// A single action that a plugin can contribute to a context menu or
/// batch-action toolbar.
class PluginAction {
  final String id;
  final String label;
  final IconData icon;
  final VoidCallback action;

  const PluginAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.action,
  });
}

/// Provides scoped access to core services for an enabled plugin.
/// Plugins do NOT reach into the app's global state directly; they go
/// through this context to keep boundaries clean.
class PluginContext {
  /// Access to the track/library repository for querying tracks, albums, etc.
  final TrackLibrary trackLibrary;

  /// Safe tag read/write service. All tag writes go through here.
  final TagIO tagIO;

  /// Schedules CPU-heavy work (tag writes, ML inference) in isolates
  /// so the UI thread never blocks.
  final BatchJobScheduler batchJobScheduler;

  /// Logging sink for plugin debug output.
  final Logger logger;

  const PluginContext({
    required this.trackLibrary,
    required this.tagIO,
    required this.batchJobScheduler,
    required this.logger,
  });
}




/// Metadata about a plugin, typically loaded from a manifest or defined
/// at compile time.
class PluginManifest {
  final String id;
  final String displayName;
  final String version;
  final List<String> capabilities;
  final String? minAppVersion;
  final String description;

  const PluginManifest({
    required this.id,
    required this.displayName,
    required this.version,
    required this.capabilities,
    this.minAppVersion,
    required this.description,
  });
}

/// Every plugin in Ivoe Music extends this abstract class.
///
/// Design rationale:
/// - Some reference Flutter music apps do not expose a plugin system and
///   instead couple features directly to the core UI.
/// - Ivoe Music's premise is clean modularity: a new plugin should not
///   touch core player code or other plugin code.
abstract class AudioPlugin {
  /// Unique identifier in reverse-DNS style, e.g. "com.ivoe.lyrics".
  String get id;

  /// Human-readable display name shown in the Plugin Manager.
  String get displayName;

  /// Semantic version string, e.g. "1.0.0".
  String get version;

  /// Declared capabilities — what this plugin is allowed to do.
  Set<PluginCapability> get capabilities;

  /// Called when the plugin is enabled by the user.
  /// Override to initialize resources, register listeners, etc.
  Future<void> onEnable(PluginContext context);

  /// Called when the plugin is disabled or the app shuts down.
  /// Override to clean up resources.
  Future<void> onDisable();

  /// Return actions for a track's context menu. Default: none.
  List<PluginAction> trackContextMenuActions(dynamic track) => const [];

  /// Return batch actions for the library view (multi-select). Default: none.
  List<PluginAction> libraryBatchActions() => const [];

  /// Return a settings screen widget for this plugin. Default: none.
  Widget? settingsScreen() => null;

  /// Return an overlay widget for the Now Playing screen. Default: none.
  Widget? nowPlayingOverlay(dynamic track) => null;
}