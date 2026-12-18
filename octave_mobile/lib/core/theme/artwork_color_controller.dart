import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../player/player_controller.dart';

class ArtworkColorController extends ChangeNotifier {
  ArtworkColorController(this._player) {
    _sub = _player.changes.listen((_) => _onTrackChanged());
    _onTrackChanged();
  }

  final PlayerController _player;
  StreamSubscription<void>? _sub;

  final Map<String, Color> _seedCache = {};
  final Map<String, List<Color>> _paletteCache = {};

  String? _currentVideoId;
  Color? _activeSeedColor;

  Color? get activeSeedColor => _activeSeedColor;

  void _onTrackChanged() {
    final song = _player.current;
    if (song == null) {
      if (_currentVideoId != null || _activeSeedColor != null) {
        _currentVideoId = null;
        _activeSeedColor = null;
        notifyListeners();
      }
      return;
    }

    if (song.videoId == _currentVideoId) return;
    _currentVideoId = song.videoId;

    final cached = _seedCache[song.videoId];
    if (cached != null) {
      if (_activeSeedColor != cached) {
        _activeSeedColor = cached;
        notifyListeners();
      }
      return;
    }

    final urls = song.artworkFallbackUrls;
    if (urls.isEmpty) return;

    unawaited(_extractForSong(song.videoId, urls));
  }

  Future<void> _extractForSong(String videoId, List<String> urls) async {
    for (final url in urls) {
      try {
        final scheme = await ColorScheme.fromImageProvider(
          provider: CachedNetworkImageProvider(url),
          brightness: Brightness.dark,
        );
        final seed = scheme.primary;
        _seedCache[videoId] = seed;
        _paletteCache[url] = _buildSwatches(scheme);
        if (_currentVideoId == videoId && _activeSeedColor != seed) {
          _activeSeedColor = seed;
          notifyListeners();
        }
        return;
      } catch (_) {}
    }
  }

  Future<List<Color>> extractPalette(String imageUrl) async {
    final cached = _paletteCache[imageUrl];
    if (cached != null) return cached;
    if (imageUrl.isEmpty) return defaultSwatches;

    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: CachedNetworkImageProvider(imageUrl),
        brightness: Brightness.dark,
      );
      final swatches = _buildSwatches(scheme);
      _paletteCache[imageUrl] = swatches;
      return swatches;
    } catch (_) {
      return defaultSwatches;
    }
  }

  static List<Color> _buildSwatches(ColorScheme scheme) {
    final darkDominant = Color.alphaBlend(
      scheme.primary.withValues(alpha: 0.34),
      const Color(0xFF1A2226),
    );
    final vibrant = Color.alphaBlend(
      scheme.primary.withValues(alpha: 0.72),
      const Color(0xFF1E1E22),
    );
    final secondary = Color.alphaBlend(
      scheme.tertiary.withValues(alpha: 0.45),
      const Color(0xFF1F1D24),
    );
    final lightPastel = Color.alphaBlend(
      scheme.primary.withValues(alpha: 0.24),
      const Color(0xFFF0EEF5),
    );
    return [
      darkDominant,
      vibrant,
      secondary,
      const Color(0xFF141416),
      lightPastel,
    ];
  }

  static const List<Color> defaultSwatches = [
    Color(0xFF283A40),
    Color(0xFF3A2D4F),
    Color(0xFF42272A),
    Color(0xFF141416),
    Color(0xFFEBEBF0),
  ];

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
