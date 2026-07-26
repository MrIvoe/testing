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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Object? startupError;
  IvoeAudioHandler? audioHandler;
  try {
    audioHandler = await AudioService.init(
      builder: () => IvoeAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.example.ivoe_music.channel.audio',
        androidNotificationChannelName: 'Ivoe Music playback',
        androidNotificationIcon: 'mipmap/ic_launcher',
        androidNotificationOngoing: true,
      ),
    );
  } catch (e) {
    startupError = e;
  }

  // Initialize core services
  final playerService = PlayerService();
  if (audioHandler != null) {
    playerService.attachHandler(audioHandler);
  } else {
    // Playback services unavailable; app still runs but playback controls are inert
  }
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
    startupError: startupError,
  ));
}

/// Root widget for Ivoe Music.
class IvoeMusicApp extends StatelessWidget {
  final PluginRegistry pluginRegistry;
  final PlayerService playerService;
  final TrackLibrary library;
  final Object? startupError;

  const IvoeMusicApp({
    super.key,
    required this.pluginRegistry,
    required this.playerService,
    required this.library,
    this.startupError,
  });

  @override
  Widget build(BuildContext context) {
    if (startupError != null) {
      return MaterialApp(
        title: 'Ivoe Music',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
          useMaterial3: true,
        ),
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, size: 48),
                  const SizedBox(height: 16),
                  Text('Startup error', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text('$startupError', textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      );
    }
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