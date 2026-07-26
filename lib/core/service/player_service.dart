/// PlayerService — manages audio playback state.
///
/// Design rationale:
/// - Reference apps use just_audio as the playback engine with a singleton
///   controller, wired to audio_service for a real OS media session
///   (notification, lock screen, headset buttons).
/// - Ivoe Music follows the same pattern: PlayerService is the UI-facing
///   singleton that screens talk to. It does not touch just_audio directly;
///   instead it delegates to an [IvoeAudioHandler] (attached once at
///   startup via [attachHandler]) and mirrors that handler's state back
///   into this class's existing ReactiveValue fields, so no UI code needs
///   to change.
///
///   Previously this class only simulated playback (setting state to
///   "playing" after a fixed delay, with no handler and no audio engine at
///   all) — nothing actually played. That stub has been removed.
library;

import 'dart:async';
import 'package:logger/logger.dart';
import 'package:audio_service/audio_service.dart' as audio_service;
import 'package:just_audio/just_audio.dart' as ja;

import '../model/track.dart';
import 'audio_handler.dart';

/// Playback states.
enum PlaybackState {
  idle,
  loading,
  playing,
  paused,
  stopped,
}

/// A simple reactive value holder.
class ReactiveValue<T> {
  T _value;
  final List<void Function(T)> _listeners = [];

  ReactiveValue(this._value);

  T get value => _value;

  set value(T newValue) {
    if (newValue != _value) {
      _value = newValue;
      for (final listener in _listeners) {
        listener(newValue);
      }
    }
  }

  void listen(void Function(T) listener) {
    _listeners.add(listener);
  }

  void dispose() {
    _listeners.clear();
  }
}

/// Manages audio playback for Ivoe Music.
class PlayerService {
  static final PlayerService _instance = PlayerService._internal();
  factory PlayerService() => _instance;
  PlayerService._internal();

  final Logger _logger = Logger();

  IvoeAudioHandler? _handler;
  StreamSubscription<audio_service.PlaybackState>? _stateSub;
  StreamSubscription<audio_service.MediaItem?>? _mediaItemSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;

  final ReactiveValue<PlaybackState> playbackState = ReactiveValue<PlaybackState>(PlaybackState.idle);
  final ReactiveValue<Track?> currentTrack = ReactiveValue<Track?>(null);
  final ReactiveValue<Duration> position = ReactiveValue<Duration>(Duration.zero);
  final ReactiveValue<Duration> duration = ReactiveValue<Duration>(Duration.zero);
  final ReactiveValue<double> volume = ReactiveValue<double>(1.0);
  final ReactiveValue<bool> isShuffled = ReactiveValue<bool>(false);
  final ReactiveValue<int> repeatMode = ReactiveValue<int>(0); // 0=none, 1=one, 2=all

  final List<Track> _queue = [];
  int _currentIndex = -1;

  bool get isPlaying => playbackState.value == PlaybackState.playing;
  bool get hasPrevious => _currentIndex > 0;
  bool get hasNext => _currentIndex < _queue.length - 1;

  /// Whether a real playback engine is attached. If false, all playback
  /// calls are safely ignored (this only happens if attachHandler() was
  /// never called at startup, which is a programming error).
  bool get isAttached => _handler != null;

  /// Wire this service to a live [IvoeAudioHandler] created via
  /// `AudioService.init()` in main(). Must be called once at startup,
  /// before any playback calls.
  void attachHandler(IvoeAudioHandler handler) {
    _handler = handler;

    _stateSub?.cancel();
    _mediaItemSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();

    _stateSub = handler.playbackState.listen((state) {
      if (state.processingState == audio_service.AudioProcessingState.error) {
        playbackState.value = PlaybackState.stopped;
      } else if (state.playing) {
        playbackState.value = PlaybackState.playing;
      } else if (state.processingState == audio_service.AudioProcessingState.loading ||
          state.processingState == audio_service.AudioProcessingState.buffering) {
        playbackState.value = PlaybackState.loading;
      } else if (state.processingState == audio_service.AudioProcessingState.idle) {
        playbackState.value = PlaybackState.idle;
      } else {
        playbackState.value = PlaybackState.paused;
      }
    });

    // Keep currentTrack/queue index in sync even when just_audio advances
    // tracks on its own (natural end-of-track), not just when next()/
    // previous() are called from the UI.
    _mediaItemSub = handler.mediaItem.listen((item) {
      if (item == null) return;
      final idx = _queue.indexWhere((t) => t.path == item.id);
      if (idx != -1) {
        _currentIndex = idx;
        currentTrack.value = _queue[idx];
      }
    });

    _positionSub = handler.positionStream.listen((p) => position.value = p);
    _durationSub = handler.durationStream.listen((d) => duration.value = d ?? Duration.zero);
  }

  /// Play a single track immediately (replaces the queue with just this track).
  Future<void> playTrack(Track track) async {
    await playQueue([track], startIndex: 0);
  }

  /// Play a queue of tracks starting from [startIndex].
  Future<void> playQueue(List<Track> tracks, {int startIndex = 0}) async {
    if (tracks.isEmpty) return;

    _queue
      ..clear()
      ..addAll(tracks);
    _currentIndex = startIndex.clamp(0, tracks.length - 1);

    currentTrack.value = _queue[_currentIndex];
    _logger.i('Playing: ${currentTrack.value?.displayName}');

    final handler = _handler;
    if (handler == null) {
      _logger.w('PlayerService.playQueue called before attachHandler(); playback unavailable.');
      playbackState.value = PlaybackState.stopped;
      return;
    }

    playbackState.value = PlaybackState.loading;
    await handler.setTracks(_queue, startIndex: _currentIndex);
  }

  Future<void> play() async {
    if (_handler == null || currentTrack.value == null) return;
    await _handler!.play();
  }

  Future<void> pause() async {
    if (_handler == null) return;
    await _handler!.pause();
  }

  Future<void> stop() async {
    if (_handler == null) return;
    await _handler!.stop();
  }

  Future<void> seek(Duration position) async {
    if (_handler == null) return;
    await _handler!.seek(position);
  }

  Future<void> next() async {
    if (!hasNext || _handler == null) return;
    await _handler!.skipToNext();
  }

  Future<void> previous() async {
    if (!hasPrevious || _handler == null) return;
    await _handler!.skipToPrevious();
  }

  void toggleShuffle() {
    isShuffled.value = !isShuffled.value;
    _handler?.setShuffleModeEnabled(isShuffled.value);
  }

  void cycleRepeatMode() {
    repeatMode.value = (repeatMode.value + 1) % 3;
    final ja.LoopMode mode;
    switch (repeatMode.value) {
      case 1:
        mode = ja.LoopMode.one;
        break;
      case 2:
        mode = ja.LoopMode.all;
        break;
      default:
        mode = ja.LoopMode.off;
    }
    _handler?.setLoopMode(mode);
  }

  void dispose() {
    _stateSub?.cancel();
    _mediaItemSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    playbackState.dispose();
    currentTrack.dispose();
    position.dispose();
    duration.dispose();
    volume.dispose();
    isShuffled.dispose();
    repeatMode.dispose();
    _queue.clear();
  }
}
