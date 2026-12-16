import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/music_models.dart';

class SearchHistoryController extends ChangeNotifier {
  static const _kHistoryKey = 'search_history_v1';
  static const _kRecentSongsKey = 'search_recent_songs_v1';
  static const _maxEntries = 20;
  static const _maxRecentSongs = 15;

  final List<String> _queries = [];
  final List<Song> _recentSongs = [];

  List<String> get queries => List.unmodifiable(_queries);
  List<Song> get recentSongs => List.unmodifiable(_recentSongs);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_kHistoryKey);
    if (saved != null) {
      _queries
        ..clear()
        ..addAll(saved.where((q) => q.trim().isNotEmpty));
    }

    final rawSongs = prefs.getString(_kRecentSongsKey);
    if (rawSongs != null && rawSongs.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSongs);
        if (decoded is List) {
          final restored = <Song>[];
          for (final item in decoded) {
            if (item is Map) {
              final song = Song.fromJson(Map<String, dynamic>.from(item));
              if (song.videoId.isNotEmpty) restored.add(song);
            }
          }
          _recentSongs
            ..clear()
            ..addAll(restored);
        }
      } catch (e) {
        debugPrint('Failed loading recent search songs: $e');
      }
    }
    notifyListeners();
  }

  Future<void> add(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final lower = trimmed.toLowerCase();
    _queries.removeWhere((q) => q.toLowerCase() == lower);
    _queries.insert(0, trimmed);
    if (_queries.length > _maxEntries) {
      _queries.removeRange(_maxEntries, _queries.length);
    }
    notifyListeners();
    await _persistQueries();
  }

  Future<void> remove(String query) async {
    _queries.remove(query);
    notifyListeners();
    await _persistQueries();
  }

  Future<void> clear() async {
    _queries.clear();
    notifyListeners();
    await _persistQueries();
  }

  Future<void> addRecentSong(Song song) async {
    if (song.videoId.isEmpty) return;
    _recentSongs.removeWhere((s) => s.videoId == song.videoId);
    _recentSongs.insert(0, song);
    if (_recentSongs.length > _maxRecentSongs) {
      _recentSongs.removeRange(_maxRecentSongs, _recentSongs.length);
    }
    notifyListeners();
    await _persistSongs();
  }

  Future<void> removeRecentSong(String videoId) async {
    _recentSongs.removeWhere((s) => s.videoId == videoId);
    notifyListeners();
    await _persistSongs();
  }

  Future<void> clearRecentSongs() async {
    _recentSongs.clear();
    notifyListeners();
    await _persistSongs();
  }

  Future<void> _persistQueries() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kHistoryKey, _queries);
  }

  Future<void> _persistSongs() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_recentSongs.map((s) => s.toJson()).toList());
    await prefs.setString(_kRecentSongsKey, encoded);
  }
}
