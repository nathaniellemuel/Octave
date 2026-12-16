import 'dart:convert';
import 'package:http/http.dart' as http;
import '../innertube/music_repository.dart';
import '../models/music_models.dart';

class LyricLine {
  const LyricLine({
    this.timestamp,
    required this.text,
  });

  final Duration? timestamp;
  final String text;
}

class LyricsResult {
  const LyricsResult({
    required this.lines,
    required this.isSynced,
    required this.source,
  });

  final List<LyricLine> lines;
  final bool isSynced;
  final String source;

  int activeIndexAt(Duration position) {
    if (!isSynced || lines.isEmpty) return -1;
    var active = -1;
    for (var i = 0; i < lines.length; i++) {
      final ts = lines[i].timestamp;
      if (ts != null && ts <= position) {
        active = i;
      } else if (ts != null && ts > position) {
        break;
      }
    }
    return active;
  }
}

class LyricsService {
  static final Map<String, LyricsResult?> _cache = {};

  static String cleanTitle(String raw) {
    return raw
        .replaceAll(
          RegExp(
            r'\s*[\(\[](?:official\s*(?:music\s*)?video|official\s*audio|lyrics?|audio|visualizer|hd|hq|mv|feat\.?[^\)\]]*|ft\.?[^\)\]]*)[\)\]]',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static List<LyricLine> parseLrc(String lrc) {
    final pattern = RegExp(r'\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]');
    final lines = <LyricLine>[];

    for (final rawLine in lrc.split('\n')) {
      final matches = pattern.allMatches(rawLine).toList();
      if (matches.isEmpty) continue;
      final text = rawLine.replaceAll(pattern, '').trim();
      if (text.isEmpty) continue;

      for (final m in matches) {
        final mins = int.tryParse(m.group(1) ?? '') ?? 0;
        final secs = int.tryParse(m.group(2) ?? '') ?? 0;
        final fracStr = m.group(3) ?? '0';
        final ms = switch (fracStr.length) {
          1 => (int.tryParse(fracStr) ?? 0) * 100,
          2 => (int.tryParse(fracStr) ?? 0) * 10,
          _ => int.tryParse(fracStr.substring(0, 3)) ?? 0,
        };
        lines.add(
          LyricLine(
            timestamp: Duration(minutes: mins, seconds: secs, milliseconds: ms),
            text: text,
          ),
        );
      }
    }

    lines.sort((a, b) =>
        (a.timestamp ?? Duration.zero).compareTo(b.timestamp ?? Duration.zero));
    return lines;
  }

  static List<LyricLine> parsePlain(String plain) {
    return plain
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .map((l) => LyricLine(text: l))
        .toList();
  }

  static Future<LyricsResult?> fetchLyrics(
    Song song,
    MusicRepository repository, {
    http.Client? client,
  }) async {
    if (_cache.containsKey(song.videoId)) {
      return _cache[song.videoId];
    }

    final httpClient = client ?? http.Client();
    final ownClient = client == null;
    try {
      LyricsResult? result = await _searchLrcLib(
        httpClient,
        title: song.title,
        artist: song.artist,
        durationSeconds: song.duration?.inSeconds,
      );

      if (result == null) {
        final stripped = cleanTitle(song.title);
        if (stripped.isNotEmpty && stripped != song.title) {
          result = await _searchLrcLib(
            httpClient,
            title: stripped,
            artist: song.artist,
            durationSeconds: song.duration?.inSeconds,
          );
        }
      }

      if (result == null) {
        try {
          final plain = await repository.lyrics(song.videoId);
          if (plain != null && plain.trim().isNotEmpty) {
            final lines = parsePlain(plain);
            if (lines.isNotEmpty) {
              result = LyricsResult(
                lines: lines,
                isSynced: false,
                source: 'YouTube Music',
              );
            }
          }
        } catch (_) {}
      }

      _cache[song.videoId] = result;
      return result;
    } finally {
      if (ownClient) httpClient.close();
    }
  }

  static Future<LyricsResult?> _searchLrcLib(
    http.Client client, {
    required String title,
    required String artist,
    int? durationSeconds,
  }) async {
    try {
      final params = <String, String>{'track_name': title};
      if (artist.trim().isNotEmpty && artist != 'Unknown Artist') {
        params['artist_name'] = artist.split(',').first.trim();
      }
      final uri = Uri.https('lrclib.net', '/api/search', params);
      final resp = await client.get(
        uri,
        headers: const {'User-Agent': 'Octave/0.2.0'},
      ).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;

      final decoded = jsonDecode(resp.body);
      if (decoded is! List || decoded.isEmpty) return null;

      final candidates = decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      candidates.sort((a, b) {
        final aSynced =
            (a['syncedLyrics'] as String? ?? '').trim().isNotEmpty ? 0 : 1;
        final bSynced =
            (b['syncedLyrics'] as String? ?? '').trim().isNotEmpty ? 0 : 1;
        if (aSynced != bSynced) return aSynced.compareTo(bSynced);

        if (durationSeconds != null && durationSeconds > 0) {
          final aDur = ((a['duration'] as num?)?.toDouble() ?? 0).round();
          final bDur = ((b['duration'] as num?)?.toDouble() ?? 0).round();
          return (aDur - durationSeconds)
              .abs()
              .compareTo((bDur - durationSeconds).abs());
        }
        return 0;
      });

      for (final c in candidates) {
        final synced = (c['syncedLyrics'] as String? ?? '').trim();
        if (synced.isNotEmpty) {
          final parsed = parseLrc(synced);
          if (parsed.isNotEmpty) {
            return LyricsResult(
              lines: parsed,
              isSynced: true,
              source: 'LRCLIB',
            );
          }
        }
        final plain = (c['plainLyrics'] as String? ?? '').trim();
        if (plain.isNotEmpty) {
          final parsed = parsePlain(plain);
          if (parsed.isNotEmpty) {
            return LyricsResult(
              lines: parsed,
              isSynced: false,
              source: 'LRCLIB',
            );
          }
        }
      }
    } catch (_) {}
    return null;
  }
}
