/// PluginRegistry — manages plugin lifecycle and lookup.
///
/// Design rationale:
/// - Some reference apps register features directly in settings and tightly
///   couple them to UI pages.
/// - Ivoe Music's PluginRegistry centralizes all plugin registration,
///   enabling/disabling, and capability lookup. Plugins are compiled in
///   at build time but toggled at runtime via settings.
library;

import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:logger/logger.dart';

import 'audio_plugin.dart';

/// Manages the lifecycle of all registered plugins.
class PluginRegistry {
  final Logger _logger = Logger();
  final Map<String, AudioPlugin> _allPlugins = {};
  final Map<String, AudioPlugin> _enabledPlugins = {};
  final Map<String, PluginContext> _pluginContexts = {};
  final List<PluginStateListener> _listeners = [];

  bool _initialized = false;

  /// Register a plugin. Must be called before [initialize].
  void registerPlugin(AudioPlugin plugin) {
    if (_initialized) {
      _logger.w('Cannot register plugin ${plugin.id} after initialization');
      return;
    }
    _allPlugins[plugin.id] = plugin;
    _logger.i('Registered plugin: ${plugin.id} (${plugin.displayName})');
  }

  /// Initialize the registry with the given context services.
  /// Only plugins that are enabled in settings will be activated.
  Future<void> initialize({
    required dynamic trackLibrary,
    required dynamic tagIO,
    required dynamic batchJobScheduler,
  }) async {
    if (_initialized) return;
    _initialized = true;

    for (final entry in _allPlugins.entries) {
      final plugin = entry.value;
      final context = PluginContext(
        trackLibrary: trackLibrary,
        tagIO: tagIO,
        batchJobScheduler: batchJobScheduler,
        logger: _logger,
      );
      _pluginContexts[plugin.id] = context;

      // In a real app, check saved settings to see if this plugin was enabled.
      // For now, enable all plugins by default.
      await enablePlugin(plugin.id);
    }
  }

  /// Enable a plugin by ID.
  Future<void> enablePlugin(String id) async {
    final plugin = _allPlugins[id];
    if (plugin == null) {
      _logger.w('Cannot enable unknown plugin: $id');
      return;
    }
    if (_enabledPlugins.containsKey(id)) {
      _logger.i('Plugin $id is already enabled');
      return;
    }

    final context = _pluginContexts[id];
    if (context == null) {
      _logger.e('No context available for plugin $id');
      return;
    }

    try {
      await plugin.onEnable(context);
      _enabledPlugins[id] = plugin;
      _notifyListeners();
      _logger.i('Enabled plugin: $id');
    } catch (e) {
      _logger.e('Failed to enable plugin $id: $e');
    }
  }

  /// Disable a plugin by ID.
  Future<void> disablePlugin(String id) async {
    final plugin = _enabledPlugins[id];
    if (plugin == null) {
      _logger.i('Plugin $id is not enabled');
      return;
    }

    try {
      await plugin.onDisable();
      _enabledPlugins.remove(id);
      _notifyListeners();
      _logger.i('Disabled plugin: $id');
    } catch (e) {
      _logger.e('Failed to disable plugin $id: $e');
    }
  }

  /// Whether a plugin is currently enabled.
  bool isEnabled(String id) => _enabledPlugins.containsKey(id);

  /// Get an enabled plugin by ID.
  AudioPlugin? getPlugin(String id) => _enabledPlugins[id];

  /// Get all registered plugins (enabled and disabled).
  List<AudioPlugin> get allPlugins => _allPlugins.values.toList();

  /// Get all enabled plugins.
  List<AudioPlugin> get enabledPlugins => _enabledPlugins.values.toList();

  /// Get the context for a plugin.
  PluginContext? getContext(String id) => _pluginContexts[id];

  /// Get all plugins that have a specific capability.
  List<AudioPlugin> getPluginsWithCapability(PluginCapability capability) {
    return _enabledPlugins.values
        .where((p) => p.capabilities.contains(capability))
        .toList();
  }

  /// Get all context menu actions from enabled plugins for a given track.
  List<PluginAction> getTrackContextMenuActions(dynamic track) {
    final actions = <PluginAction>[];
    for (final plugin in _enabledPlugins.values) {
      actions.addAll(plugin.trackContextMenuActions(track));
    }
    return actions;
  }

  /// Get all batch actions from enabled plugins.
  List<PluginAction> getLibraryBatchActions() {
    final actions = <PluginAction>[];
    for (final plugin in _enabledPlugins.values) {
      actions.addAll(plugin.libraryBatchActions());
    }
    return actions;
  }

  /// Get all now-playing overlays from enabled plugins.
  List<Widget> getNowPlayingOverlays(dynamic track) {
    final overlays = <Widget>[];
    for (final plugin in _enabledPlugins.values) {
      final overlay = plugin.nowPlayingOverlay(track);
      if (overlay != null) {
        overlays.add(overlay);
      }
    }
    return overlays;
  }

  /// Add a listener for plugin state changes.
  void addListener(PluginStateListener listener) {
    _listeners.add(listener);
  }

  void _notifyListeners() {
    for (final listener in _listeners) {
      listener.onPluginStateChanged();
    }
  }

  /// Dispose all enabled plugins.
  Future<void> dispose() async {
    for (final plugin in _enabledPlugins.values) {
      try {
        await plugin.onDisable();
      } catch (e) {
        _logger.e('Error disposing plugin ${plugin.id}: $e');
      }
    }
    _enabledPlugins.clear();
    _initialized = false;
  }
}

/// Interface for objects that want to be notified of plugin state changes.
abstract class PluginStateListener {
  void onPluginStateChanged();
}
