import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/music_models.dart';

enum StatsRange { week, month, year, allTime }

class PlayEvent {
  const PlayEvent({
    required this.song,
    required this.timestamp,
    required this.listenedSeconds,
  });

  final Song song;
  final DateTime timestamp;
  final int listenedSeconds;

  PlayEvent copyWith({int? listenedSeconds}) => PlayEvent(
    song: song,
    timestamp: timestamp,
    listenedSeconds: listenedSeconds ?? this.listenedSeconds,
  );

  Map<String, dynamic> toJson() => {
    'song': song.toJson(),
    'timestamp': timestamp.toIso8601String(),
    'listenedSeconds': listenedSeconds,
  };

  factory PlayEvent.fromJson(Map<String, dynamic> json) {
    return PlayEvent(
      song: Song.fromJson(Map<String, dynamic>.from(json['song'] as Map)),
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      listenedSeconds: (json['listenedSeconds'] as num?)?.toInt() ?? 0,
    );
  }
}

class RankedSong {
  const RankedSong({
    required this.song,
    required this.playCount,
    required this.totalSeconds,
  });

  final Song song;
  final int playCount;
  final int totalSeconds;
}

class RankedArtist {
  const RankedArtist({
    required this.artist,
    required this.playCount,
    required this.totalSeconds,
    required this.thumbnailUrl,
  });

  final String artist;
  final int playCount;
  final int totalSeconds;
  final String thumbnailUrl;
}

class ListeningStatsController extends ChangeNotifier {
  static const _kEventsKey = 'listening_events_v1';
  static const _maxEvents = 5000;

  final List<PlayEvent> _events = [];

  List<PlayEvent> get events => List.unmodifiable(_events);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kEventsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final restored = <PlayEvent>[];
      for (final item in decoded) {
        if (item is Map) {
          final ev = PlayEvent.fromJson(Map<String, dynamic>.from(item));
          if (ev.song.videoId.isNotEmpty) restored.add(ev);
        }
      }
      _events
        ..clear()
        ..addAll(restored);
      notifyListeners();
    } catch (e) {
      debugPrint('Failed loading listening stats: $e');
    }
  }

  Future<void> recordPlay(
    Song song, {
    int listenedSeconds = 0,
    DateTime? timestamp,
  }) async {
    if (song.videoId.isEmpty) return;
    final ev = PlayEvent(
      song: song,
      timestamp: timestamp ?? DateTime.now(),
      listenedSeconds: listenedSeconds.clamp(0, 36000),
    );
    _events.insert(0, ev);
    if (_events.length > _maxEvents) {
      _events.removeRange(_maxEvents, _events.length);
    }
    notifyListeners();
    await _persist();
  }

  Future<void> addListenSecondsToLatest(String videoId, int seconds) async {
    if (seconds <= 0 || _events.isEmpty) return;
    final idx = _events.indexWhere((e) => e.song.videoId == videoId);
    if (idx < 0 || idx > 3) return;
    final current = _events[idx];
    _events[idx] = current.copyWith(
      listenedSeconds: (current.listenedSeconds + seconds).clamp(0, 36000),
    );
    notifyListeners();
    await _persist();
  }

  List<PlayEvent> _eventsInRange(StatsRange range, {DateTime? now}) {
    if (range == StatsRange.allTime) return _events;
    final ref = now ?? DateTime.now();
    final cutoff = switch (range) {
      StatsRange.week => ref.subtract(const Duration(days: 7)),
      StatsRange.month => ref.subtract(const Duration(days: 30)),
      StatsRange.year => DateTime(ref.year, 1, 1),
      StatsRange.allTime => DateTime.fromMillisecondsSinceEpoch(0),
    };
    return _events.where((e) => !e.timestamp.isBefore(cutoff)).toList();
  }

  List<Song> recentlyPlayed({int limit = 12}) {
    final seen = <String>{};
    final out = <Song>[];
    for (final ev in _events) {
      if (seen.add(ev.song.videoId)) {
        out.add(ev.song);
        if (out.length >= limit) break;
      }
    }
    return out;
  }

  List<RankedSong> topSongs(
    StatsRange range, {
    int limit = 100,
    DateTime? now,
  }) {
    final list = _eventsInRange(range, now: now);
    final counts = <String, int>{};
    final secs = <String, int>{};
    final songsById = <String, Song>{};

    for (final ev in list) {
      final id = ev.song.videoId;
      counts[id] = (counts[id] ?? 0) + 1;
      secs[id] = (secs[id] ?? 0) + ev.listenedSeconds;
      songsById.putIfAbsent(id, () => ev.song);
    }

    final ranked = counts.keys.map((id) {
      return RankedSong(
        song: songsById[id]!,
        playCount: counts[id]!,
        totalSeconds: secs[id]!,
      );
    }).toList()
      ..sort((a, b) {
        final byCount = b.playCount.compareTo(a.playCount);
        if (byCount != 0) return byCount;
        return b.totalSeconds.compareTo(a.totalSeconds);
      });

    return ranked.take(limit).toList();
  }

  List<RankedArtist> topArtists(
    StatsRange range, {
    int limit = 30,
    DateTime? now,
  }) {
    final list = _eventsInRange(range, now: now);
    final counts = <String, int>{};
    final secs = <String, int>{};
    final thumbs = <String, String>{};

    for (final ev in list) {
      final artist = ev.song.artist.trim().isEmpty
          ? 'Unknown Artist'
          : ev.song.artist.trim();
      counts[artist] = (counts[artist] ?? 0) + 1;
      secs[artist] = (secs[artist] ?? 0) + ev.listenedSeconds;
      if (!thumbs.containsKey(artist) && ev.song.highResThumb.isNotEmpty) {
        thumbs[artist] = ev.song.highResThumb;
      }
    }

    final ranked = counts.keys.map((artist) {
      return RankedArtist(
        artist: artist,
        playCount: counts[artist]!,
        totalSeconds: secs[artist]!,
        thumbnailUrl: thumbs[artist] ?? '',
      );
    }).toList()
      ..sort((a, b) {
        final byCount = b.playCount.compareTo(a.playCount);
        if (byCount != 0) return byCount;
        return b.totalSeconds.compareTo(a.totalSeconds);
      });

    return ranked.take(limit).toList();
  }

  int totalSeconds(StatsRange range, {DateTime? now}) {
    var sum = 0;
    for (final ev in _eventsInRange(range, now: now)) {
      sum += ev.listenedSeconds;
    }
    return sum;
  }

  int totalPlays(StatsRange range, {DateTime? now}) =>
      _eventsInRange(range, now: now).length;

  int uniqueSongCount(StatsRange range, {DateTime? now}) =>
      _eventsInRange(range, now: now).map((e) => e.song.videoId).toSet().length;

  int uniqueArtistCount(StatsRange range, {DateTime? now}) =>
      _eventsInRange(range, now: now).map((e) => e.song.artist).toSet().length;

  List<int> hourlyPlayCounts(StatsRange range, {DateTime? now}) {
    final buckets = List<int>.filled(24, 0);
    for (final ev in _eventsInRange(range, now: now)) {
      buckets[ev.timestamp.hour]++;
    }
    return buckets;
  }

  int peakListeningHour(StatsRange range, {DateTime? now}) {
    final list = _eventsInRange(range, now: now);
    if (list.isEmpty) return 20;
    final buckets = hourlyPlayCounts(range, now: now);
    var bestHour = 0;
    for (var h = 1; h < 24; h++) {
      if (buckets[h] > buckets[bestHour]) bestHour = h;
    }
    return bestHour;
  }

  int peakHourPlayCount(StatsRange range, {DateTime? now}) {
    final buckets = hourlyPlayCounts(range, now: now);
    var best = 0;
    for (final count in buckets) {
      if (count > best) best = count;
    }
    return best;
  }

  Set<DateTime> activeDaysInYear(int year) {
    final days = <DateTime>{};
    for (final ev in _events) {
      if (ev.timestamp.year == year) {
        days.add(DateTime(year, ev.timestamp.month, ev.timestamp.day));
      }
    }
    return days;
  }

  ({int days, DateTime? start, DateTime? end}) longestStreak(int year) {
    final sorted = activeDaysInYear(year).toList()..sort();
    if (sorted.isEmpty) return (days: 0, start: null, end: null);

    var bestLen = 1;
    var bestStart = sorted.first;
    var bestEnd = sorted.first;

    var curLen = 1;
    var curStart = sorted.first;

    for (var i = 1; i < sorted.length; i++) {
      final diff = sorted[i].difference(sorted[i - 1]).inDays;
      if (diff == 1) {
        curLen++;
      } else {
        curLen = 1;
        curStart = sorted[i];
      }
      if (curLen >= bestLen) {
        bestLen = curLen;
        bestStart = curStart;
        bestEnd = sorted[i];
      }
    }
    return (days: bestLen, start: bestStart, end: bestEnd);
  }

  int longestSessionSeconds(int year) {
    final yearEvents = _events.where((e) => e.timestamp.year == year).toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    if (yearEvents.isEmpty) return 0;

    int eventDuration(PlayEvent e) =>
        e.listenedSeconds > 0 ? e.listenedSeconds : 180;

    var best = eventDuration(yearEvents.first);
    var current = best;
    for (var i = 1; i < yearEvents.length; i++) {
      final gap = yearEvents[i].timestamp.difference(yearEvents[i - 1].timestamp);
      if (gap.inMinutes <= 30) {
        current += eventDuration(yearEvents[i]);
      } else {
        current = eventDuration(yearEvents[i]);
      }
      if (current > best) best = current;
    }
    return best;
  }

  ({DateTime? date, int plays}) biggestDay(int year) {
    final counts = <DateTime, int>{};
    for (final ev in _events) {
      if (ev.timestamp.year == year) {
        final day = DateTime(year, ev.timestamp.month, ev.timestamp.day);
        counts[day] = (counts[day] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return (date: null, plays: 0);
    DateTime? bestDate;
    var bestPlays = 0;
    for (final entry in counts.entries) {
      if (entry.value > bestPlays ||
          (entry.value == bestPlays &&
              bestDate != null &&
              entry.key.isAfter(bestDate))) {
        bestPlays = entry.value;
        bestDate = entry.key;
      }
    }
    return (date: bestDate, plays: bestPlays);
  }

  List<String> uniqueArtworks(
    StatsRange range, {
    int limit = 12,
    DateTime? now,
  }) {
    final seen = <String>{};
    final out = <String>[];
    for (final ev in _eventsInRange(range, now: now)) {
      final art = ev.song.highResThumb.isNotEmpty
          ? ev.song.highResThumb
          : ev.song.thumbnailUrl;
      if (art.isNotEmpty && seen.add(art)) {
        out.add(art);
        if (out.length >= limit) break;
      }
    }
    return out;
  }

  int estimatedListeningAge(StatsRange range, {DateTime? now}) {
    final plays = totalPlays(range, now: now);
    final artists = uniqueArtistCount(range, now: now);
    final peak = peakListeningHour(range, now: now);
    final seed = (plays * 3 + artists * 5 + peak * 2) % 16;
    return 17 + seed;
  }

  Future<void> clearHistory() async {
    _events.clear();
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_events.map((e) => e.toJson()).toList());
    await prefs.setString(_kEventsKey, encoded);
  }

  static String formatDuration(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (hours > 0) return '${hours}h ${minutes}m';
    return '${minutes}m';
  }
}
