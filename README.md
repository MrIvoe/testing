# Ivoe Music

Ivoe Music is a local-first, plugin-based music player built in Flutter/Dart for Android, desktop, and future cross-platform expansion. The app is designed to keep the core experience simple while letting advanced features such as tagging, lyrics, featured-artist cleanup, and mood/genre analysis live behind a modular plugin system.

> Ivoe Music is an independent app and its architecture is shaped by proven cross-platform music app patterns rather than copied source.

## What the app does

Ivoe Music combines the core pieces of a music player into one experience:

- Library browsing across tracks, albums, and artists
- Local playback with a simple now-playing experience
- Plugin-based feature extensions for tagging and metadata work
- Safe tag editing through a shared write layer with preview and undo support
- A modular foundation for future features such as batch processing, analysis, and automation

## Current status

The app currently includes:

- A Flutter-based UI with library, albums, artists, settings, and now-playing screens
- A lightweight playback service with reactive playback state
- A local library service backed by SQLite for metadata and track organization
- A shared tag service for safe read/write operations and backup history
- Built-in plugins for:
  - Tag editing
  - Featured-artist normalization
  - Lyrics handling
  - Mood/genre analysis scaffolding

## Core design goals

- Local-first: the app is designed to work without requiring cloud services for core playback or tagging
- Modular: advanced features live behind a common plugin interface instead of being hard-wired into the player
- Safe metadata editing: all tag changes flow through one service with preview and undo protection
- Standard tag formats: the app aims to preserve portability by working with common metadata formats such as ID3v2, Vorbis Comments, and MP4 atoms
- Cross-platform: one codebase is intended to support mobile and desktop targets

## Architecture overview

The project is organized around a small core plus feature plugins:

- [lib/main.dart](lib/main.dart) — app entry point and service initialization
- [lib/core/plugin/audio_plugin.dart](lib/core/plugin/audio_plugin.dart) — plugin interface and capability model
- [lib/core/plugin/plugin_registry.dart](lib/core/plugin/plugin_registry.dart) — plugin registration and lifecycle management
- [lib/core/service/tag_io.dart](lib/core/service/tag_io.dart) — safe tag read/write layer
- [lib/core/service/library_service.dart](lib/core/service/library_service.dart) — library indexing, storage, and querying
- [lib/core/service/player_service.dart](lib/core/service/player_service.dart) — playback state management
- [lib/ui/screens/home_screen.dart](lib/ui/screens/home_screen.dart) — main navigation and UI screens

### Plugin model

Plugins implement a shared interface and declare their capabilities up front. This makes it possible to enable or disable features without coupling each one directly to the core player.

## Built-in plugin set

### Tag Editor Plugin
- Edit common metadata fields such as title, artist, album, genre, and track information
- Uses the shared TagIO layer for safe writes and preview-based behavior

### Lyrics Plugin
- Supports local lyrics handling and a now-playing overlay experience
- Designed to work locally first, with network lookup kept optional

### Featured Artist Normalizer
- Detects common featuring patterns and helps normalize artist strings
- Supports batch-friendly preview/apply workflows

### Mood & Genre Plugin
- Provides scaffolding for audio analysis and metadata tagging workflows
- Intended to support a companion-service path first, with future on-device inference as an option

## Tech stack

- Flutter + Dart
- SQLite via sqflite
- Path provider and local storage helpers
- just_audio for playback
- flutter_media_metadata for tag access
- Provider-style state flow and Material UI

## Getting started

### Prerequisites

- Flutter SDK installed and configured
- A supported emulator/device or desktop target

### Install dependencies

```bash
flutter pub get
```

### Run the app

```bash
flutter run -d windows
```

You can also use:

```bash
flutter run -d linux
flutter run -d macos
flutter run -d android
```

### Android note

Android builds include file access permissions for local media access and metadata work. These are configured in the Android manifest and may need to be adjusted for specific device behavior.

## Project structure

```text
lib/
  main.dart
  core/
    model/
    plugin/
    service/
    ui/
  plugins/
    featured_artist/
    lyrics/
    mood_genre/
    tag_editor/
```

## Roadmap

Planned work includes:

- Expanding the library scanning and indexing experience
- Improving batch editing and preview workflows
- Strengthening plugin settings and UI integration
- Adding richer lyrics and metadata workflows
- Expanding the mood/genre analysis path and future offline inference options

## Notes

Ivoe Music is currently an evolving app rather than a finished media suite. The project is intentionally structured so that new capabilities can be added as plugins without disrupting the core player experience.

## License

This project does not currently include a license file. If you plan to distribute or reuse it publicly, add an appropriate license before doing so.
