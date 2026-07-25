/// UI Screens for Ivoe Music — Library, Now Playing, Plugin Manager, Settings.
library;

import 'package:flutter/material.dart';

import '../../core/model/track.dart';
import '../../core/model/album_artist_playlist.dart';
import '../../core/plugin/audio_plugin.dart';
import '../../core/plugin/plugin_registry.dart';
import '../../core/service/player_service.dart';
import '../../core/service/library_service.dart';

/// Main home screen with library navigation.
class HomeScreen extends StatefulWidget {
  final PluginRegistry pluginRegistry;
  final PlayerService playerService;
  final TrackLibrary library;

  const HomeScreen({
    super.key,
    required this.pluginRegistry,
    required this.playerService,
    required this.library,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    widget.playerService.playbackState.listen((_) {
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      LibraryScreen(
        pluginRegistry: widget.pluginRegistry,
        playerService: widget.playerService,
        library: widget.library,
      ),
      NowPlayingScreen(
        playerService: widget.playerService,
        pluginRegistry: widget.pluginRegistry,
      ),
      AlbumsScreen(library: widget.library),
      SettingsScreen(pluginRegistry: widget.pluginRegistry),
    ];

    return Scaffold(
      body: screens[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.library_music), label: 'Library'),
          BottomNavigationBarItem(icon: Icon(Icons.music_note), label: 'Now Playing'),
          BottomNavigationBarItem(icon: Icon(Icons.album), label: 'Albums'),
          BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}

/// Library screen — lists all tracks.
class LibraryScreen extends StatelessWidget {
  final PluginRegistry pluginRegistry;
  final PlayerService playerService;
  final TrackLibrary library;

  const LibraryScreen({
    super.key,
    required this.pluginRegistry,
    required this.playerService,
    required this.library,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Library')),
      body: FutureBuilder<List<Track>>(
        future: library.getAllTracks(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final tracks = snapshot.data ?? [];
          if (tracks.isEmpty) {
            return const Center(child: Text('No tracks found. Add music folders in Settings.'));
          }
          return ListView.builder(
            itemCount: tracks.length,
            itemBuilder: (context, index) {
              final track = tracks[index];
              return ListTile(
                leading: const Icon(Icons.music_note),
                title: Text(track.displayName),
                subtitle: Text(track.displayArtist),
                trailing: Text(track.durationString),
                onTap: () => playerService.playTrack(track),
              );
            },
          );
        },
      ),
    );
  }
}

/// Albums screen — lists all albums.
class AlbumsScreen extends StatelessWidget {
  final TrackLibrary library;

  const AlbumsScreen({super.key, required this.library});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Albums')),
      body: FutureBuilder<List<Album>>(
        future: library.getAllAlbums(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final albums = snapshot.data ?? [];
          if (albums.isEmpty) {
            return const Center(child: Text('No albums found.'));
          }
          return ListView.builder(
            itemCount: albums.length,
            itemBuilder: (context, index) {
              final album = albums[index];
              return ListTile(
                leading: const Icon(Icons.album),
                title: Text(album.name),
                subtitle: Text('${album.displayArtist} • ${album.trackCount} tracks'),
                onTap: () {},
              );
            },
          );
        },
      ),
    );
  }
}

/// Artists screen — lists all artists.
class ArtistsScreen extends StatelessWidget {
  final TrackLibrary library;

  const ArtistsScreen({super.key, required this.library});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Artists')),
      body: FutureBuilder<List<Artist>>(
        future: library.getAllArtists(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final artists = snapshot.data ?? [];
          if (artists.isEmpty) {
            return const Center(child: Text('No artists found.'));
          }
          return ListView.builder(
            itemCount: artists.length,
            itemBuilder: (context, index) {
              final artist = artists[index];
              return ListTile(
                leading: const Icon(Icons.person),
                title: Text(artist.name),
                subtitle: Text('${artist.trackCount} tracks • ${artist.albumCount} albums'),
                onTap: () {},
              );
            },
          );
        },
      ),
    );
  }
}

/// Now Playing screen with plugin overlays.
class NowPlayingScreen extends StatelessWidget {
  final PlayerService playerService;
  final PluginRegistry pluginRegistry;

  const NowPlayingScreen({
    super.key,
    required this.playerService,
    required this.pluginRegistry,
  });

  @override
  Widget build(BuildContext context) {
    final track = playerService.currentTrack.value;
    if (track == null) return const Scaffold(body: Center(child: Text('No track playing')));

    final overlays = pluginRegistry.getNowPlayingOverlays(track);

    return Scaffold(
      appBar: AppBar(title: const Text('Now Playing')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.music_note, size: 120),
            const SizedBox(height: 24),
            Text(track.displayName,
                style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
            Text(track.displayArtist,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.grey)),
            Text('${track.displayAlbum} • ${track.durationString}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey)),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.skip_previous),
                  onPressed: playerService.hasPrevious ? playerService.previous : null,
                ),
                IconButton(
                  icon: Icon(playerService.isPlaying ? Icons.pause : Icons.play_arrow),
                  onPressed: playerService.isPlaying ? playerService.pause : playerService.play,
                ),
                IconButton(
                  icon: const Icon(Icons.skip_next),
                  onPressed: playerService.hasNext ? playerService.next : null,
                ),
              ],
            ),
            if (overlays.isNotEmpty) ...[
              const SizedBox(height: 24),
              ...overlays,
            ],
          ],
        ),
      ),
    );
  }
}

/// Settings screen with plugin management entry point.
class SettingsScreen extends StatelessWidget {
  final PluginRegistry pluginRegistry;

  const SettingsScreen({super.key, required this.pluginRegistry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.extension),
            title: const Text('Plugin Manager'),
            subtitle: const Text('Enable/disable plugins and view capabilities'),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PluginManagerScreen(pluginRegistry: pluginRegistry),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.info),
            title: const Text('About Ivoe Music'),
            onTap: () {},
          ),
        ],
      ),
    );
  }
}

/// Plugin Manager screen — lists all plugins, enable/disable, show capabilities.
class PluginManagerScreen extends StatefulWidget {
  final PluginRegistry pluginRegistry;

  const PluginManagerScreen({super.key, required this.pluginRegistry});

  @override
  State<PluginManagerScreen> createState() => _PluginManagerScreenState();
}

class _PluginManagerScreenState extends State<PluginManagerScreen> {
  @override
  void initState() {
    super.initState();
    widget.pluginRegistry.addListener(_PluginStateListener(() {
      if (mounted) setState(() {});
    }));
  }

  @override
  Widget build(BuildContext context) {
    final allPlugins = widget.pluginRegistry.allPlugins;

    return Scaffold(
      appBar: AppBar(title: const Text('Plugin Manager')),
      body: allPlugins.isEmpty
          ? const Center(child: Text('No plugins registered.'))
          : ListView.builder(
              itemCount: allPlugins.length,
              itemBuilder: (context, index) {
                final plugin = allPlugins[index];
                final isEnabled = widget.pluginRegistry.isEnabled(plugin.id);

                return ExpansionTile(
                  leading: const Icon(Icons.extension),
                  title: Text(plugin.displayName),
                  subtitle: Text('v${plugin.version} • ${_capabilitiesString(plugin.capabilities)}'),
                  trailing: Switch(
                    value: isEnabled,
                    onChanged: (val) async {
                      if (val) {
                        await widget.pluginRegistry.enablePlugin(plugin.id);
                      } else {
                        await widget.pluginRegistry.disablePlugin(plugin.id);
                      }
                    },
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ID: ${plugin.id}'),
                          const SizedBox(height: 8),
                          Text('Capabilities: ${_capabilitiesString(plugin.capabilities)}'),
                          const SizedBox(height: 8),
                          if (plugin.settingsScreen() != null) ...[
                            const Text('Settings:'),
                            plugin.settingsScreen()!,
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  String _capabilitiesString(Set<PluginCapability> caps) {
    return caps.map((c) => c.toString().split('.').last).join(', ');
  }
}

/// Simple listener implementation.
class _PluginStateListener extends PluginStateListener {
  final VoidCallback callback;
  _PluginStateListener(this.callback);

  @override
  void onPluginStateChanged() {
    callback();
  }
}
