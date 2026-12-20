import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import '../theme/artwork_color_controller.dart';
import 'player_controller.dart';

class HomeWidgetBridge {
  HomeWidgetBridge(this._player, this._artworkColor) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler(_handleNativeCall);
    _playerSub = _player.changes.listen((_) => _sync());
    _artworkColor.addListener(_sync);
    _sync();
  }

  static const _channel = MethodChannel('octave/widget');

  final PlayerController _player;
  final ArtworkColorController _artworkColor;
  StreamSubscription<void>? _playerSub;
  String? _lastSignature;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method != 'command') return null;
    final cmd = call.arguments as String?;
    switch (cmd) {
      case 'toggle':
        await _player.togglePlay();
      case 'next':
        await _player.next();
      case 'previous':
        await _player.previous();
    }
    return true;
  }

  void _sync() {
    final song = _player.current;
    final title = song?.title ?? '';
    final artist = song?.artist ?? '';
    final artUrl = song != null
        ? (song.thumbnailUrl.isNotEmpty ? song.thumbnailUrl : song.highResThumb)
        : '';
    final isPlaying = _player.playing;
    final accent =
        _artworkColor.activeSeedColor?.toARGB32() ?? 0xFF4285F4;

    final sig = '$title|$artist|$artUrl|$isPlaying|$accent';
    if (sig == _lastSignature) return;
    _lastSignature = sig;

    unawaited(
      _channel.invokeMethod<bool>('updateWidget', {
        'title': title,
        'artist': artist,
        'artUrl': artUrl,
        'isPlaying': isPlaying,
        'accentColor': accent,
      }).catchError((_) => false),
    );
  }

  void dispose() {
    _playerSub?.cancel();
    _artworkColor.removeListener(_sync);
  }
}
