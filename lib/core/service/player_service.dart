/// PlayerService — manages audio playback state.
///
/// Design rationale:
/// - Reference apps use just_audio as the playback engine with a singleton
///   controller.
/// - Ivoe Music follows the same pattern: a singleton service wrapping
///   just_audio, exposing playback state as reactive streams.
library;

import 'dart:async';
import 'package:logger/logger.dart';

import '../model/track.dart';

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

  /// Play a single track immediately.
  Future<void> playTrack(Track track) async {
    _logger.i('Playing: ${track.displayName}');
    currentTrack.value = track;
    playbackState.value = PlaybackState.loading;
    duration.value = Duration(milliseconds: track.durationMs);

    // In a real app, this would call just_audio's play() method.
    await Future.delayed(const Duration(milliseconds: 100));
    playbackState.value = PlaybackState.playing;
  }

  /// Play a queue of tracks starting from [startIndex].
  Future<void> playQueue(List<Track> tracks, {int startIndex = 0}) async {
    _queue
      ..clear()
      ..addAll(tracks);
    _currentIndex = startIndex;
    if (_queue.isNotEmpty) {
      await playTrack(_queue[_currentIndex]);
    }
  }

  Future<void> play() async {
    if (currentTrack.value != null) {
      playbackState.value = PlaybackState.playing;
    }
  }

  Future<void> pause() async {
    playbackState.value = PlaybackState.paused;
  }

  Future<void> stop() async {
    playbackState.value = PlaybackState.stopped;
  }

  Future<void> seek(Duration position) async {
    this.position.value = position;
  }

  Future<void> next() async {
    if (hasNext) {
      _currentIndex++;
      await playTrack(_queue[_currentIndex]);
    }
  }

  Future<void> previous() async {
    if (hasPrevious) {
      _currentIndex--;
      await playTrack(_queue[_currentIndex]);
    }
  }

  void toggleShuffle() {
    isShuffled.value = !isShuffled.value;
  }

  void cycleRepeatMode() {
    repeatMode.value = (repeatMode.value + 1) % 3;
  }

  void dispose() {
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
