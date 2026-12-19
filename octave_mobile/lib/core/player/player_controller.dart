import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart' as ja;
import '../engine/youtube_engine.dart';
import '../innertube/music_repository.dart';
import '../models/music_models.dart';
import '../stats/listening_stats_controller.dart';

enum PlayerRepeatMode { off, all, one }

class PlayerController extends ChangeNotifier {
  PlayerController(
    this._engine,
    this._repository, {
    this.stats,
  }) {
    _engineSub = _engine.states.listen(_onEngineState);
    _localPosSub = _localPlayer.positionStream.listen((pos) {
      if (!_playingLocal) return;
      _position = pos;
      _emit();
    });
    _localDurSub = _localPlayer.durationStream.listen((dur) {
      if (!_playingLocal || dur == null || dur <= Duration.zero) return;
      _duration = dur;
      _emit();
    });
    _localStateSub = _localPlayer.playerStateStream.listen((state) {
      if (!_playingLocal) return;
      _playing = state.playing;
      _buffering = state.processingState == ja.ProcessingState.loading ||
          state.processingState == ja.ProcessingState.buffering;
      if (state.playing) {
        _markPlayStarted();
      } else {
        _flushListenedTime();
      }
      if (state.processingState == ja.ProcessingState.completed &&
          !_handlingEnd) {
        _handlingEnd = true;
        unawaited(_advance());
      }
      _emit();
    });
    unawaited(_initAudioSession());
  }

  final YouTubeEngine _engine;
  final MusicRepository _repository;
  final ListeningStatsController? stats;
  final ja.AudioPlayer _localPlayer = ja.AudioPlayer();

  StreamSubscription<void>? _noisySub;
  StreamSubscription<EngineState>? _engineSub;
  StreamSubscription<Duration>? _localPosSub;
  StreamSubscription<Duration?>? _localDurSub;
  StreamSubscription<ja.PlayerState>? _localStateSub;
  final StreamController<void> _changeStream =
      StreamController<void>.broadcast();

  final List<Song> _queue = [];
  int _index = -1;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;
  bool _buffering = false;
  bool _ad = false;
  bool _shuffle = false;
  bool _playingLocal = false;
  bool _muted = false;
  PlayerRepeatMode _repeatMode = PlayerRepeatMode.off;
  bool _fetchingRadio = false;
  bool _handlingEnd = false;

  String? _recordedPlayVideoId;
  DateTime? _playSegmentStartedAt;

  List<Song> get queue => List.unmodifiable(_queue);
  int get index => _index;
  Song? get current =>
      (_index >= 0 && _index < _queue.length) ? _queue[_index] : null;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get playing => _playing;
  bool get buffering => _buffering;
  bool get ad => _ad;
  bool get shuffle => _shuffle;
  bool get isPlayingLocal => _playingLocal;
  bool get muted => _muted;
  PlayerRepeatMode get repeatMode => _repeatMode;
  Stream<void> get changes => _changeStream.stream;

  Future<void> _initAudioSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      _noisySub = session.becomingNoisyEventStream.listen((_) {
        if (_playing) {
          unawaited(pause());
        }
      });
    } catch (e) {
      debugPrint('AudioSession init skipped: $e');
    }
  }

  void _markPlayStarted() {
    final song = current;
    if (song == null || _ad) return;
    _playSegmentStartedAt ??= DateTime.now();
    if (_recordedPlayVideoId != song.videoId) {
      _recordedPlayVideoId = song.videoId;
      unawaited(stats?.recordPlay(song));
    }
  }

  void _flushListenedTime() {
    final started = _playSegmentStartedAt;
    final song = current;
    _playSegmentStartedAt = null;
    if (started == null || song == null) return;
    final elapsed = DateTime.now().difference(started).inSeconds;
    if (elapsed > 0) {
      unawaited(stats?.addListenSecondsToLatest(song.videoId, elapsed));
    }
  }

  void _emit() {
    notifyListeners();
    if (!_changeStream.isClosed) {
      _changeStream.add(null);
    }
  }

  Future<void> playSongs(List<Song> songs, {int startIndex = 0}) async {
    if (songs.isEmpty) return;
    _flushListenedTime();
    _queue
      ..clear()
      ..addAll(songs);
    _index = startIndex.clamp(0, _queue.length - 1);
    await _playCurrent();
  }

  Future<void> playSong(Song song, {bool radio = true}) async {
    _flushListenedTime();
    _queue
      ..clear()
      ..add(song);
    _index = 0;
    await _playCurrent();
    if (radio && !song.isLocal) {
      unawaited(_appendRadioFor(song.videoId));
    }
  }

  Future<void> _appendRadioFor(String videoId) async {
    if (_fetchingRadio) return;
    _fetchingRadio = true;
    try {
      final radioSongs = await _repository.radio(videoId);
      final existingIds = _queue.map((s) => s.videoId).toSet();
      final additions = radioSongs
          .where((s) => !existingIds.contains(s.videoId))
          .toList();
      if (additions.isNotEmpty) {
        _queue.addAll(additions);
        _emit();
      }
    } catch (e) {
      debugPrint('Radio fetch failed: $e');
    } finally {
      _fetchingRadio = false;
    }
  }

  Future<void> _playCurrent() async {
    final song = current;
    if (song == null) return;
    _flushListenedTime();
    _recordedPlayVideoId = null;
    _position = Duration.zero;
    _duration = song.duration ?? Duration.zero;
    _playing = true;
    _buffering = true;
    _ad = false;
    _handlingEnd = false;

    final localPath = song.localFilePath;
    final useLocal = localPath != null &&
        localPath.isNotEmpty &&
        File(localPath).existsSync();

    if (useLocal) {
      _playingLocal = true;
      _emit();
      unawaited(_engine.pause());
      try {
        await _localPlayer.setVolume(_muted ? 0.0 : 1.0);
        await _localPlayer.setFilePath(localPath);
        unawaited(_localPlayer.play());
      } catch (e) {
        _buffering = false;
        _playing = false;
        _emit();
        debugPrint('Local player error: $e');
      }
      return;
    }

    _playingLocal = false;
    _emit();
    try {
      await _localPlayer.stop();
    } catch (_) {}

    try {
      await _engine.play(song.videoId);
    } catch (e) {
      _buffering = false;
      _playing = false;
      _emit();
      debugPrint('Engine play error: $e');
    }
  }

  void playNext(Song song) {
    if (_queue.isEmpty) {
      playSong(song);
      return;
    }
    final insertAt = (_index + 1).clamp(0, _queue.length);
    _queue.insert(insertAt, song);
    _emit();
  }

  void addToQueue(Song song) {
    if (_queue.isEmpty) {
      playSong(song);
      return;
    }
    _queue.add(song);
    _emit();
  }

  Future<void> playAt(int newIndex) async {
    if (newIndex < 0 || newIndex >= _queue.length) return;
    _index = newIndex;
    await _playCurrent();
  }

  Future<void> togglePlay() async {
    if (current == null) return;
    if (_playing) {
      await pause();
    } else {
      await resume();
    }
  }

  Future<void> pause() async {
    _flushListenedTime();
    _playing = false;
    _emit();
    if (_playingLocal) {
      await _localPlayer.pause();
    } else {
      await _engine.pause();
    }
  }

  Future<void> resume() async {
    if (current == null) return;
    _playing = true;
    _emit();
    if (_playingLocal) {
      unawaited(_localPlayer.play());
    } else {
      await _engine.resume();
    }
  }

  Future<void> stop() async {
    _flushListenedTime();
    _playing = false;
    _buffering = false;
    _position = Duration.zero;
    if (_playingLocal) {
      await _localPlayer.stop();
    } else {
      await _engine.pause();
    }
    _emit();
  }

  Future<void> clearPlayback() async {
    _flushListenedTime();
    _playing = false;
    _buffering = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _queue.clear();
    _index = -1;
    try {
      if (_playingLocal) {
        await _localPlayer.stop();
      } else {
        await _engine.pause();
      }
    } catch (_) {}
    _playingLocal = false;
    _emit();
  }

  Future<void> seek(Duration target) async {
    _position = target;
    _emit();
    if (_playingLocal) {
      await _localPlayer.seek(target);
    } else {
      await _engine.seek(target);
    }
  }

  Future<void> setMuted(bool muted) async {
    _muted = muted;
    _emit();
    try {
      await _localPlayer.setVolume(muted ? 0.0 : 1.0);
    } catch (_) {}
    try {
      await _engine.setMuted(muted);
    } catch (_) {}
  }

  Future<void> next() async {
    await _advance(userInitiated: true);
  }

  Future<void> previous() async {
    if (current == null) return;
    if (_position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    if (_index > 0) {
      _index--;
      await _playCurrent();
    } else if ((_repeatMode == PlayerRepeatMode.all || _playingLocal) &&
        _queue.length > 1) {
      _index = _queue.length - 1;
      await _playCurrent();
    } else {
      await seek(Duration.zero);
    }
  }

  void toggleShuffle() {
    _shuffle = !_shuffle;
    _emit();
  }

  void cycleRepeatMode() {
    _repeatMode = switch (_repeatMode) {
      PlayerRepeatMode.off => PlayerRepeatMode.all,
      PlayerRepeatMode.all => PlayerRepeatMode.one,
      PlayerRepeatMode.one => PlayerRepeatMode.off,
    };
    _emit();
  }

  void removeAt(int idx) {
    if (idx < 0 || idx >= _queue.length) return;
    final removedCurrent = idx == _index;
    _queue.removeAt(idx);
    if (_queue.isEmpty) {
      _flushListenedTime();
      _index = -1;
      _playing = false;
      if (_playingLocal) {
        unawaited(_localPlayer.stop());
      } else {
        unawaited(_engine.pause());
      }
    } else if (idx < _index) {
      _index--;
    } else if (removedCurrent) {
      _index = _index.clamp(0, _queue.length - 1);
      unawaited(_playCurrent());
      return;
    }
    _emit();
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    if (newIndex > oldIndex) newIndex--;
    newIndex = newIndex.clamp(0, _queue.length - 1);
    final item = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, item);

    if (_index == oldIndex) {
      _index = newIndex;
    } else if (oldIndex < _index && newIndex >= _index) {
      _index--;
    } else if (oldIndex > _index && newIndex <= _index) {
      _index++;
    }
    _emit();
  }

  Future<void> _advance({bool userInitiated = false}) async {
    if (_queue.isEmpty) return;

    if (!userInitiated && _repeatMode == PlayerRepeatMode.one) {
      _handlingEnd = false;
      await seek(Duration.zero);
      await resume();
      return;
    }

    if (_shuffle && _queue.length > 1) {
      final rng = Random();
      int nextIdx = _index;
      while (nextIdx == _index) {
        nextIdx = rng.nextInt(_queue.length);
      }
      _index = nextIdx;
      await _playCurrent();
      return;
    }

    if (_index + 1 < _queue.length) {
      _index++;
      await _playCurrent();
      return;
    }

    if (_repeatMode == PlayerRepeatMode.all) {
      _index = 0;
      await _playCurrent();
      return;
    }

    if (_playingLocal && _queue.isNotEmpty) {
      if (userInitiated || _repeatMode == PlayerRepeatMode.all) {
        _index = 0;
        await _playCurrent();
        return;
      }
      _flushListenedTime();
      _playing = false;
      _emit();
      return;
    }

    final lastId = _queue.last.videoId;
    final prevLen = _queue.length;
    await _appendRadioFor(lastId);
    if (_queue.length > prevLen) {
      _index = prevLen;
      await _playCurrent();
    } else {
      _flushListenedTime();
      _playing = false;
      _emit();
    }
  }

  void _onEngineState(EngineState state) {
    if (_playingLocal) return;
    final cur = current;
    if (cur == null) return;

    if (state.videoId.isNotEmpty && state.videoId != cur.videoId) {
      if (!_handlingEnd && _position > const Duration(seconds: 5)) {
        _handlingEnd = true;
        unawaited(_advance());
      }
      return;
    }

    _ad = state.ad;
    if (!state.ad) {
      _position = state.position;
      if (state.duration > Duration.zero) {
        _duration = state.duration;
      }
    }
    _playing = state.playing;
    _buffering = state.buffering;

    if (state.playing && !state.ad) {
      _markPlayStarted();
    } else {
      _flushListenedTime();
    }

    if (state.ended && !state.ad && !_handlingEnd) {
      _handlingEnd = true;
      unawaited(_advance());
    }

    _emit();
  }

  @override
  void dispose() {
    _flushListenedTime();
    _noisySub?.cancel();
    _engineSub?.cancel();
    _localPosSub?.cancel();
    _localDurSub?.cancel();
    _localStateSub?.cancel();
    _localPlayer.dispose();
    _changeStream.close();
    super.dispose();
  }
}
