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
            r'\s*[\(\[](?:official\s*(?:music\s*)?video|official\s*audio|official\s*lyric\s*video|lyrics?|audio|visualizer|live[^\)\]]*|hd|hq|mv|feat\.?[^\)\]]*|ft\.?[^\)\]]*)[\)\]]',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String cleanArtist(String raw) {
    var cleaned = raw
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .trim();
    final parts = cleaned.split(
      RegExp(
        r'\s*(?:,|&|;|•|\||\bfeat\.?\b|\bft\.?\b|\bx\b)\s*',
        caseSensitive: false,
      ),
    );
    final primary = parts.first.trim();
    return primary.isEmpty ? cleaned : primary;
  }

  static String normalizeForMatch(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r"[^\p{L}\p{N}\s]", unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static Set<String> _tokens(String raw) {
    final norm = normalizeForMatch(raw);
    if (norm.isEmpty) return const {};
    return norm.split(' ').where((w) => w.isNotEmpty).toSet();
  }

  static double _overlapRatio(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0;
    final common = a.intersection(b).length;
    return common / a.length;
  }

  static Map<String, dynamic>? pickBestLrcCandidate(
    List<Map<String, dynamic>> candidates, {
    required String targetTitle,
    required String targetArtist,
    int? durationSeconds,
  }) {
    final normTitle = normalizeForMatch(cleanTitle(targetTitle));
    final titleTokens = _tokens(cleanTitle(targetTitle));
    final primaryArtist = cleanArtist(targetArtist);
    final artistTokens = _tokens(primaryArtist);
    final allArtistTokens = _tokens(targetArtist);
    final hasKnownArtist =
        artistTokens.isNotEmpty && primaryArtist.toLowerCase() != 'unknown artist';

    Map<String, dynamic>? best;
    var bestScore = -1000.0;

    for (final c in candidates) {
      if (c['instrumental'] == true) continue;
      final synced = (c['syncedLyrics'] as String? ?? '').trim();
      final plain = (c['plainLyrics'] as String? ?? '').trim();
      if (synced.isEmpty && plain.isEmpty) continue;

      final cTitle = c['trackName'] as String? ?? '';
      final cArtist = c['artistName'] as String? ?? '';
      final normCTitle = normalizeForMatch(cleanTitle(cTitle));
      final cTitleTokens = _tokens(cleanTitle(cTitle));
      final cArtistTokens = _tokens(cArtist);

      final titleOverlap = _overlapRatio(titleTokens, cTitleTokens);
      final reverseTitleOverlap = _overlapRatio(cTitleTokens, titleTokens);
      final exactTitle = normTitle.isNotEmpty && normTitle == normCTitle;

      if (!exactTitle && titleOverlap < 0.5 && reverseTitleOverlap < 0.5) {
        continue;
      }

      final artistOverlap = _overlapRatio(artistTokens, cArtistTokens);
      final anyArtistOverlap = _overlapRatio(allArtistTokens, cArtistTokens);
      if (hasKnownArtist && artistOverlap == 0 && anyArtistOverlap == 0) {
        continue;
      }

      final rawDur = c['duration'];
      final cDur = rawDur is num ? rawDur.toDouble().round() : null;
      if (durationSeconds != null &&
          durationSeconds > 0 &&
          cDur != null &&
          cDur > 0 &&
          (cDur - durationSeconds).abs() > 15) {
        continue;
      }

      var score = 0.0;
      if (exactTitle) score += 50;
      score += titleOverlap * 25;
      score += reverseTitleOverlap * 10;
      score += artistOverlap * 35;
      score += anyArtistOverlap * 15;
      if (synced.isNotEmpty) {
        score += 22;
        if (duplicateTimestampRatio(synced) >= 0.25) {
          score -= 55;
        }
      }

      if (durationSeconds != null && durationSeconds > 0) {
        if (cDur != null && cDur > 0) {
          final diff = (cDur - durationSeconds).abs();
          if (diff <= 3) {
            score += 30;
          } else if (diff <= 7) {
            score += 18;
          } else {
            score += (15 - diff).toDouble();
          }
        } else {
          score -= 10;
        }
      }

      if (score > bestScore) {
        bestScore = score;
        best = c;
      }
    }

    return best;
  }

  static double duplicateTimestampRatio(String lrc) {
    final pattern = RegExp(r'\[(\d{1,2}:\d{2}(?:\.\d{1,3})?)\]');
    final seen = <String>{};
    var total = 0;
    var dups = 0;
    for (final rawLine in lrc.split('\n')) {
      final text = rawLine.replaceAll(pattern, '').trim();
      if (text.isEmpty) continue;
      final matches = pattern.allMatches(rawLine);
      for (final m in matches) {
        final ts = m.group(1) ?? '';
        if (ts.isEmpty) continue;
        total++;
        if (!seen.add(ts)) dups++;
      }
    }
    if (total == 0) return 0;
    return dups / total;
  }

  static List<LyricLine> parseLrc(String lrc) {
    final pattern = RegExp(r'\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]');
    final stripBilingualDups = duplicateTimestampRatio(lrc) >= 0.25;
    final seenMs = <int>{};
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
        final dur = Duration(minutes: mins, seconds: secs, milliseconds: ms);
        if (stripBilingualDups && !seenMs.add(dur.inMilliseconds)) {
          continue;
        }
        lines.add(LyricLine(timestamp: dur, text: text));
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

  static LyricsResult? _resultFromCandidate(Map<String, dynamic> c) {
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
    return null;
  }

  static Future<LyricsResult?> fetchLyrics(
    Song song,
    MusicRepository repository, {
    int? durationOverrideSeconds,
    http.Client? client,
  }) async {
    if (_cache.containsKey(song.videoId)) {
      return _cache[song.videoId];
    }

    final durationSeconds =
        (durationOverrideSeconds != null && durationOverrideSeconds > 0)
            ? durationOverrideSeconds
            : song.duration?.inSeconds;
    final primaryArtist = cleanArtist(song.artist);
    final strippedTitle = cleanTitle(song.title);

    final httpClient = client ?? http.Client();
    final ownClient = client == null;
    try {
      LyricsResult? bilingualFallback;
      LyricsResult? result;

      final exactRaw = await _getExactLrcLibMap(
        httpClient,
        title: song.title,
        artist: primaryArtist,
        durationSeconds: durationSeconds,
      );
      if (exactRaw != null) {
        final synced = (exactRaw['syncedLyrics'] as String? ?? '').trim();
        if (synced.isNotEmpty && duplicateTimestampRatio(synced) >= 0.25) {
          bilingualFallback = _resultFromCandidate(exactRaw);
        } else {
          result = _resultFromCandidate(exactRaw);
        }
      }

      if (result == null &&
          strippedTitle.isNotEmpty &&
          strippedTitle != song.title) {
        final exactClean = await _getExactLrcLibMap(
          httpClient,
          title: strippedTitle,
          artist: primaryArtist,
          durationSeconds: durationSeconds,
        );
        if (exactClean != null) {
          final synced = (exactClean['syncedLyrics'] as String? ?? '').trim();
          if (synced.isNotEmpty && duplicateTimestampRatio(synced) >= 0.25) {
            bilingualFallback ??= _resultFromCandidate(exactClean);
          } else {
            result = _resultFromCandidate(exactClean);
          }
        }
      }

      result ??= await _searchLrcLib(
        httpClient,
        title: strippedTitle.isNotEmpty ? strippedTitle : song.title,
        artist: primaryArtist,
        fullArtist: song.artist,
        durationSeconds: durationSeconds,
      );

      if (result == null && strippedTitle != song.title) {
        result = await _searchLrcLib(
          httpClient,
          title: song.title,
          artist: primaryArtist,
          fullArtist: song.artist,
          durationSeconds: durationSeconds,
        );
      }

      result ??= bilingualFallback;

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

  static Future<Map<String, dynamic>?> _getExactLrcLibMap(
    http.Client client, {
    required String title,
    required String artist,
    int? durationSeconds,
  }) async {
    if (artist.isEmpty || artist == 'Unknown Artist') return null;
    try {
      final params = <String, String>{
        'track_name': title,
        'artist_name': artist,
        if (durationSeconds != null && durationSeconds > 0)
          'duration': '$durationSeconds',
      };
      final uri = Uri.https('lrclib.net', '/api/get', params);
      final resp = await client.get(
        uri,
        headers: const {'User-Agent': 'Octave/0.3.1'},
      ).timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return null;
      final decoded = jsonDecode(resp.body);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      if (map['instrumental'] == true) return null;
      return map;
    } catch (_) {
      return null;
    }
  }

  static Future<LyricsResult?> _searchLrcLib(
    http.Client client, {
    required String title,
    required String artist,
    required String fullArtist,
    int? durationSeconds,
  }) async {
    try {
      final params = <String, String>{'track_name': title};
      if (artist.isNotEmpty && artist != 'Unknown Artist') {
        params['artist_name'] = artist;
      }
      final uri = Uri.https('lrclib.net', '/api/search', params);
      final resp = await client.get(
        uri,
        headers: const {'User-Agent': 'Octave/0.3.1'},
      ).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;

      final decoded = jsonDecode(resp.body);
      if (decoded is! List || decoded.isEmpty) return null;

      final candidates = decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      final best = pickBestLrcCandidate(
        candidates,
        targetTitle: title,
        targetArtist: fullArtist,
        durationSeconds: durationSeconds,
      );
      if (best == null) return null;
      return _resultFromCandidate(best);
    } catch (_) {
      return null;
    }
  }
}
