import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/music_models.dart';

class LikedSongsController extends ChangeNotifier {
  static const _kLikedKey = 'liked_songs_v1';

  final List<Song> _songs = [];

  List<Song> get songs => List.unmodifiable(_songs);

  bool isLiked(String videoId) => _songs.any((s) => s.videoId == videoId);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kLikedKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final restored = <Song>[];
      for (final item in decoded) {
        if (item is Map) {
          final song = Song.fromJson(Map<String, dynamic>.from(item));
          if (song.videoId.isNotEmpty) {
            restored.add(song);
          }
        }
      }
      _songs
        ..clear()
        ..addAll(restored);
      notifyListeners();
    } catch (e) {
      debugPrint('Failed loading liked songs: $e');
    }
  }

  Future<bool> toggle(Song song) async {
    final idx = _songs.indexWhere((s) => s.videoId == song.videoId);
    final bool nowLiked;
    if (idx >= 0) {
      _songs.removeAt(idx);
      nowLiked = false;
    } else {
      _songs.insert(0, song);
      nowLiked = true;
    }
    notifyListeners();
    await _persist();
    return nowLiked;
  }

  Future<void> remove(String videoId) async {
    _songs.removeWhere((s) => s.videoId == videoId);
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_songs.map((s) => s.toJson()).toList());
    await prefs.setString(_kLikedKey, encoded);
  }
}
