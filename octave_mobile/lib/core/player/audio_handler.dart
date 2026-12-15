import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'player_controller.dart';

class OctaveAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  OctaveAudioHandler(this._player) {
    _sub = _player.changes.listen((_) => _sync());
    _sync();
  }

  final PlayerController _player;
  StreamSubscription<void>? _sub;
  String? _lastMediaId;

  void _sync() {
    final song = _player.current;
    if (song != null) {
      final item = MediaItem(
        id: song.videoId,
        title: song.title,
        artist: song.artist,
        album: song.album ?? 'Octave',
        artUri: Uri.tryParse(song.highResThumb),
        duration: _player.duration > Duration.zero
            ? _player.duration
            : song.duration,
      );
      if (_lastMediaId != song.videoId ||
          mediaItem.value?.duration != item.duration) {
        _lastMediaId = song.videoId;
        mediaItem.add(item);
      }
    }

    final processingState = song == null
        ? AudioProcessingState.idle
        : _player.buffering
            ? AudioProcessingState.buffering
            : AudioProcessingState.ready;

    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          _player.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processingState,
        playing: _player.playing,
        updatePosition: _player.position,
        speed: _player.playing ? 1.0 : 0.0,
      ),
    );
  }

  @override
  Future<void> play() => _player.resume();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> skipToNext() => _player.next();

  @override
  Future<void> skipToPrevious() => _player.previous();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  @override
  Future<void> skipToQueueItem(int index) => _player.playAt(index);

  Future<void> disposeHandler() async {
    await _sub?.cancel();
  }
}
