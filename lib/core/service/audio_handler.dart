/// IvoeAudioHandler — bridges just_audio playback to the OS media session
/// (notification controls, lock screen, headset buttons) via audio_service.
///
/// Design rationale:
/// - PlayerService previously only faked playback state transitions after a
///   fixed delay and never touched an actual audio engine — nothing ever
///   played. Reference apps run just_audio underneath an audio_service
///   BaseAudioHandler so the OS gets a real media session; this follows the
///   same pattern.
/// - PlayerService (see player_service.dart) remains the UI-facing API and
///   simply forwards calls to this handler and mirrors its state back into
///   the app's existing ReactiveValue fields, so screens don't need to
///   change.
library;

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart' as ja;

import '../model/track.dart';

class IvoeAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  final ja.AudioPlayer _player = ja.AudioPlayer();

  /// Local Track list backing the current queue, kept in step with the
  /// inherited `queue` (List<MediaItem>) so callers can map back to full
  /// Track data (durations, tag fields, etc. that MediaItem doesn't carry).
  List<Track> _tracks = [];

  IvoeAudioHandler() {
    _player.playbackEventStream.listen(_broadcastState, onError: (Object e, StackTrace st) {
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.error,
        playing: false,
      ));
    });

    _player.currentIndexStream.listen((index) {
      if (index == null || index < 0 || index >= queue.value.length) return;
      mediaItem.add(queue.value[index]);
    });
  }

  void _broadcastState(ja.PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.stop,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 3],
      processingState: const {
        ja.ProcessingState.idle: AudioProcessingState.idle,
        ja.ProcessingState.loading: AudioProcessingState.loading,
        ja.ProcessingState.buffering: AudioProcessingState.buffering,
        ja.ProcessingState.ready: AudioProcessingState.ready,
        ja.ProcessingState.completed: AudioProcessingState.completed,
      }[_player.processingState]!,
      playing: playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: event.currentIndex,
    ));
  }

  MediaItem _toMediaItem(Track t) => MediaItem(
        id: t.path,
        title: t.displayName,
        artist: t.displayArtist,
        album: t.displayAlbum,
        duration: t.durationMs > 0 ? Duration(milliseconds: t.durationMs) : null,
      );

  /// Replace the queue with [tracks] and start playback at [startIndex].
  Future<void> setTracks(List<Track> tracks, {int startIndex = 0}) async {
    _tracks = tracks;
    queue.add(tracks.map(_toMediaItem).toList());

    final source = ja.ConcatenatingAudioSource(
      children: tracks.map((t) => ja.AudioSource.uri(Uri.file(t.path))).toList(),
    );

    try {
      await _player.setAudioSource(source, initialIndex: startIndex.clamp(0, tracks.length - 1));
      await _player.play();
    } catch (e) {
      playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.error,
        playing: false,
      ));
    }
  }

  Track? get currentTrack {
    final index = _player.currentIndex;
    if (index == null || index < 0 || index >= _tracks.length) return null;
    return _tracks[index];
  }

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    await _player.seek(Duration.zero, index: index);
  }

  @override
  Future<void> skipToNext() => _player.seekToNext();

  @override
  Future<void> skipToPrevious() => _player.seekToPrevious();

  Future<void> setVolume(double volume) => _player.setVolume(volume);

  Future<void> setShuffleModeEnabled(bool enabled) async {
    await _player.setShuffleModeEnabled(enabled);
    if (enabled) await _player.shuffle();
  }

  Future<void> setLoopMode(ja.LoopMode mode) => _player.setLoopMode(mode);

  @override
  Future<void> onTaskRemoved() async {
    await _player.stop();
    await super.onTaskRemoved();
  }

  Future<void> disposePlayer() => _player.dispose();
}
