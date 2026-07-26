/// Ivoe Music — All-in-One Plugin-Based Music Player
///
/// Entry point. Initializes all core services, registers all plugins,
/// and launches the Flutter app.
library;

import 'package:flutter/material.dart';
import 'package:audio_service/audio_service.dart';

import 'core/plugin/plugin_registry.dart';
import 'core/service/audio_handler.dart';
import 'core/service/player_service.dart';
import 'core/service/library_service.dart';
import 'core/service/batch_job_scheduler.dart';
import 'core/service/tag_io.dart';
import 'plugins/tag_editor/tag_editor_plugin.dart';
import 'plugins/featured_artist/featured_artist_plugin.dart';
import 'plugins/lyrics/lyrics_plugin.dart';
import 'plugins/mood_genre/mood_genre_plugin.dart';
import 'ui/screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Real playback engine (just_audio) wired to the OS media session
  // (notification, lock screen, headset buttons) via audio_service.
  final audioHandler = await AudioService.init(
    builder: () => IvoeAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.example.ivoe_music.channel.audio',
      androidNotificationChannelName: 'Ivoe Music playback',
      androidNotificationIcon: 'mipmap/ic_launcher',
      androidNotificationOngoing: true,
    ),
  );

  // Initialize core services
  final playerService = PlayerService()..attachHandler(audioHandler);
  final library = TrackLibrary();
  final tagIO = TagIO();
  final batchJobScheduler = BatchJobScheduler();
  final pluginRegistry = PluginRegistry();

  // Register all plugins (compiled in at build time)
  pluginRegistry.registerPlugin(TagEditorPlugin());
  pluginRegistry.registerPlugin(FeaturedArtistPlugin());
  pluginRegistry.registerPlugin(LyricsPlugin());
  pluginRegistry.registerPlugin(MoodGenrePlugin());

  // Initialize the plugin registry with context services
  await pluginRegistry.initialize(
    trackLibrary: library,
    tagIO: tagIO,
    batchJobScheduler: batchJobScheduler,
  );

  runApp(IvoeMusicApp(
    pluginRegistry: pluginRegistry,
    playerService: playerService,
    library: library,
  ));
}

/// Root widget for Ivoe Music.
class IvoeMusicApp extends StatelessWidget {
  final PluginRegistry pluginRegistry;
  final PlayerService playerService;
  final TrackLibrary library;

  const IvoeMusicApp({
    super.key,
    required this.pluginRegistry,
    required this.playerService,
    required this.library,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ivoe Music',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: HomeScreen(
        pluginRegistry: pluginRegistry,
        playerService: playerService,
        library: library,
      ),
    );
  }
}
