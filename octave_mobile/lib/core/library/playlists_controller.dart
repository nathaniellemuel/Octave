import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/music_models.dart';

class UserPlaylist {
  const UserPlaylist({
    required this.id,
    required this.name,
    required this.songs,
    required this.createdAt,
    this.coverImagePath,
  });

  final String id;
  final String name;
  final List<Song> songs;
  final DateTime createdAt;
  final String? coverImagePath;

  UserPlaylist copyWith({
    String? name,
    List<Song>? songs,
    String? coverImagePath,
    bool clearCover = false,
  }) {
    return UserPlaylist(
      id: id,
      name: name ?? this.name,
      songs: songs ?? this.songs,
      createdAt: createdAt,
      coverImagePath: clearCover ? null : (coverImagePath ?? this.coverImagePath),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'songs': songs.map((s) => s.toJson()).toList(),
    'createdAt': createdAt.toIso8601String(),
    if (coverImagePath != null) 'coverImagePath': coverImagePath,
  };

  factory UserPlaylist.fromJson(Map<String, dynamic> json) {
    final rawSongs = json['songs'];
    final parsedSongs = <Song>[];
    if (rawSongs is List) {
      for (final item in rawSongs) {
        if (item is Map) {
          final song = Song.fromJson(Map<String, dynamic>.from(item));
          if (song.videoId.isNotEmpty) parsedSongs.add(song);
        }
      }
    }
    return UserPlaylist(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Untitled Playlist',
      songs: parsedSongs,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      coverImagePath: json['coverImagePath'] as String?,
    );
  }
}

class PlaylistsController extends ChangeNotifier {
  static const _kPlaylistsKey = 'user_playlists_v1';

  final List<UserPlaylist> _playlists = [];

  List<UserPlaylist> get playlists => List.unmodifiable(_playlists);

  UserPlaylist? byId(String id) {
    for (final p in _playlists) {
      if (p.id == id) return p;
    }
    return null;
  }

  bool containsSong(String playlistId, String videoId) {
    final p = byId(playlistId);
    if (p == null) return false;
    return p.songs.any((s) => s.videoId == videoId);
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kPlaylistsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final restored = <UserPlaylist>[];
      for (final item in decoded) {
        if (item is Map) {
          final pl = UserPlaylist.fromJson(Map<String, dynamic>.from(item));
          if (pl.id.isNotEmpty) restored.add(pl);
        }
      }
      _playlists
        ..clear()
        ..addAll(restored);
      notifyListeners();
    } catch (e) {
      debugPrint('Failed loading playlists: $e');
    }
  }

  Future<UserPlaylist> createPlaylist(
    String name, {
    List<Song> initialSongs = const [],
  }) async {
    final trimmed = name.trim().isEmpty ? 'Untitled Playlist' : name.trim();
    final seen = <String>{};
    final unique = <Song>[];
    for (final s in initialSongs) {
      if (seen.add(s.videoId)) unique.add(s);
    }
    final playlist = UserPlaylist(
      id: 'pl_${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
      songs: unique,
      createdAt: DateTime.now(),
    );
    _playlists.insert(0, playlist);
    notifyListeners();
    await _persist();
    return playlist;
  }

  Future<void> renamePlaylist(String id, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final idx = _playlists.indexWhere((p) => p.id == id);
    if (idx < 0) return;
    _playlists[idx] = _playlists[idx].copyWith(name: trimmed);
    notifyListeners();
    await _persist();
  }

  Future<void> setPlaylistCover(String id, String? sourceImagePath) async {
    final idx = _playlists.indexWhere((p) => p.id == id);
    if (idx < 0) return;
    final current = _playlists[idx];

    if (sourceImagePath == null || sourceImagePath.isEmpty) {
      final oldPath = current.coverImagePath;
      if (oldPath != null && oldPath.isNotEmpty) {
        try {
          final f = File(oldPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      _playlists[idx] = current.copyWith(clearCover: true);
      notifyListeners();
      await _persist();
      return;
    }

    try {
      final src = File(sourceImagePath);
      if (!await src.exists()) return;
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/playlist_covers');
      if (!await dir.exists()) await dir.create(recursive: true);

      final oldPath = current.coverImagePath;
      if (oldPath != null && oldPath.isNotEmpty && oldPath != sourceImagePath) {
        try {
          final oldFile = File(oldPath);
          if (await oldFile.exists()) await oldFile.delete();
        } catch (_) {}
      }

      final stamp = DateTime.now().millisecondsSinceEpoch;
      final destPath = '${dir.path}/${id}_$stamp.jpg';
      await src.copy(destPath);
      _playlists[idx] = current.copyWith(coverImagePath: destPath);
      notifyListeners();
      await _persist();
    } catch (e) {
      debugPrint('Failed setting playlist cover: $e');
    }
  }

  Future<void> deletePlaylist(String id) async {
    final existing = byId(id);
    if (existing?.coverImagePath != null) {
      try {
        final f = File(existing!.coverImagePath!);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    _playlists.removeWhere((p) => p.id == id);
    notifyListeners();
    await _persist();
  }

  Future<bool> addSong(String playlistId, Song song) async {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return false;
    final current = _playlists[idx];
    if (current.songs.any((s) => s.videoId == song.videoId)) return false;
    _playlists[idx] = current.copyWith(songs: [...current.songs, song]);
    notifyListeners();
    await _persist();
    return true;
  }

  Future<int> addSongs(String playlistId, List<Song> songs) async {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return 0;
    final current = _playlists[idx];
    final existingIds = current.songs.map((s) => s.videoId).toSet();
    final additions = <Song>[];
    for (final s in songs) {
      if (existingIds.add(s.videoId)) additions.add(s);
    }
    if (additions.isEmpty) return 0;
    _playlists[idx] =
        current.copyWith(songs: [...current.songs, ...additions]);
    notifyListeners();
    await _persist();
    return additions.length;
  }

  Future<void> removeSong(String playlistId, String videoId) async {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return;
    final current = _playlists[idx];
    final updated =
        current.songs.where((s) => s.videoId != videoId).toList();
    _playlists[idx] = current.copyWith(songs: updated);
    notifyListeners();
    await _persist();
  }

  Future<bool> toggleSongInPlaylist(String playlistId, Song song) async {
    if (containsSong(playlistId, song.videoId)) {
      await removeSong(playlistId, song.videoId);
      return false;
    }
    return addSong(playlistId, song);
  }

  Future<void> reorderSongs(
    String playlistId,
    int oldIndex,
    int newIndex,
  ) async {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx < 0) return;
    final songs = List<Song>.from(_playlists[idx].songs);
    if (oldIndex < 0 || oldIndex >= songs.length) return;
    if (newIndex > oldIndex) newIndex--;
    newIndex = newIndex.clamp(0, songs.length - 1);
    final moved = songs.removeAt(oldIndex);
    songs.insert(newIndex, moved);
    _playlists[idx] = _playlists[idx].copyWith(songs: songs);
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_playlists.map((p) => p.toJson()).toList());
    await prefs.setString(_kPlaylistsKey, encoded);
  }
}
