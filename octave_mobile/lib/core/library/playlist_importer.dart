import 'dart:convert';
import 'package:http/http.dart' as http;
import '../innertube/music_repository.dart';
import '../models/music_models.dart';

enum ImportPlatform { spotify, appleMusic, youtubeMusic }

class ImportedTrackMeta {
  const ImportedTrackMeta({required this.title, required this.artist});
  final String title;
  final String artist;
}

class ParsedExternalPlaylist {
  const ParsedExternalPlaylist({required this.name, required this.tracks});
  final String name;
  final List<ImportedTrackMeta> tracks;
}

class ImportedPlaylistResult {
  const ImportedPlaylistResult({
    required this.name,
    required this.songs,
    required this.totalSourceTracks,
  });

  final String name;
  final List<Song> songs;
  final int totalSourceTracks;
}

class PlaylistImporter {
  static const _browserUa =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  static String? extractYoutubePlaylistId(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.hasQuery && uri.queryParameters.containsKey('list')) {
      final listId = uri.queryParameters['list']?.trim() ?? '';
      if (listId.isNotEmpty) return listId;
    }
    if (RegExp(r'^(VL|PL|OLAK|RDCLAK)[A-Za-z0-9_-]{6,}$').hasMatch(trimmed)) {
      return trimmed.startsWith('VL') ? trimmed.substring(2) : trimmed;
    }
    return null;
  }

  static String? extractSpotifyPlaylistId(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    final uriMatch =
        RegExp(r'spotify:playlist:([A-Za-z0-9]+)').firstMatch(trimmed);
    if (uriMatch != null) return uriMatch.group(1);

    final urlMatch = RegExp(
      r'open\.spotify\.com/(?:intl-[a-z-]+/)?(?:embed/)?playlist/([A-Za-z0-9]+)',
    ).firstMatch(trimmed);
    if (urlMatch != null) return urlMatch.group(1);
    return null;
  }

  static ParsedExternalPlaylist parseSpotifyEmbedHtml(String html) {
    String name = 'Spotify Playlist';
    final tracks = <ImportedTrackMeta>[];

    final nextDataMatch = RegExp(
      r'<script[^>]*id="__NEXT_DATA__"[^>]*>([\s\S]*?)</script>',
      caseSensitive: false,
    ).firstMatch(html);

    if (nextDataMatch != null) {
      try {
        final decoded = jsonDecode(nextDataMatch.group(1)!);
        final entity = _digMap(decoded, [
          'props',
          'pageProps',
          'state',
          'data',
          'entity',
        ]);
        if (entity is Map) {
          final rawName = entity['name'] ?? entity['title'];
          if (rawName is String && rawName.trim().isNotEmpty) {
            name = rawName.trim();
          }
          final trackList = entity['trackList'];
          if (trackList is List) {
            for (final item in trackList) {
              if (item is Map) {
                final title = (item['title'] as String? ?? '').trim();
                final artist = (item['subtitle'] as String? ?? '').trim();
                if (title.isNotEmpty) {
                  tracks.add(ImportedTrackMeta(title: title, artist: artist));
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    if (tracks.isEmpty) {
      final titleMatch = RegExp(r'<title>([^<]+)</title>', caseSensitive: false)
          .firstMatch(html);
      if (titleMatch != null) {
        final clean = titleMatch.group(1)!
            .replaceAll(RegExp(r'\s*[-|]\s*playlist by.*$', caseSensitive: false), '')
            .replaceAll(RegExp(r'\s*\|\s*Spotify.*$', caseSensitive: false), '')
            .trim();
        if (clean.isNotEmpty) name = clean;
      }

      final pairRegex = RegExp(
        r'"title"\s*:\s*"([^"]+)"[^{}]*?"subtitle"\s*:\s*"([^"]+)"',
      );
      for (final m in pairRegex.allMatches(html)) {
        final t = _unescapeJsonString(m.group(1) ?? '');
        final a = _unescapeJsonString(m.group(2) ?? '');
        if (t.isNotEmpty) {
          tracks.add(ImportedTrackMeta(title: t, artist: a));
        }
      }
    }

    return ParsedExternalPlaylist(name: name, tracks: tracks);
  }

  static ParsedExternalPlaylist parseAppleMusicHtml(String html) {
    String name = 'Apple Music Playlist';
    final tracks = <ImportedTrackMeta>[];

    final ldMatches = RegExp(
      r'<script[^>]*type="application/ld\+json"[^>]*>([\s\S]*?)</script>',
      caseSensitive: false,
    ).allMatches(html);

    for (final m in ldMatches) {
      try {
        final decoded = jsonDecode(m.group(1)!);
        if (decoded is Map) {
          final rawName = decoded['name'];
          if (rawName is String && rawName.trim().isNotEmpty) {
            name = rawName.trim();
          }
          final rawTracks = decoded['track'];
          if (rawTracks is List) {
            for (final item in rawTracks) {
              if (item is Map) {
                final title = (item['name'] as String? ?? '').trim();
                var artist = '';
                final byArtist = item['byArtist'];
                if (byArtist is Map && byArtist['name'] is String) {
                  artist = (byArtist['name'] as String).trim();
                } else if (byArtist is List &&
                    byArtist.isNotEmpty &&
                    byArtist.first is Map &&
                    (byArtist.first as Map)['name'] is String) {
                  artist = ((byArtist.first as Map)['name'] as String).trim();
                }
                if (title.isNotEmpty) {
                  tracks.add(ImportedTrackMeta(title: title, artist: artist));
                }
              }
            }
          }
          if (tracks.isNotEmpty) {
            return ParsedExternalPlaylist(name: name, tracks: tracks);
          }
        }
      } catch (_) {}
    }

    final titleMeta = RegExp(
      r'<meta[^>]*property="og:title"[^>]*content="([^"]+)"',
      caseSensitive: false,
    ).firstMatch(html);
    if (titleMeta != null) {
      final clean = titleMeta.group(1)!
          .replaceAll(RegExp(r'\s+on Apple Music.*$', caseSensitive: false), '')
          .trim();
      if (clean.isNotEmpty) name = clean;
    }

    final songMatches = RegExp(
      r'"title"\s*:\s*"([^"]+)"[^{}]{0,220}?"artistName"\s*:\s*"([^"]+)"',
    ).allMatches(html);
    final seen = <String>{};
    for (final m in songMatches) {
      final t = _unescapeJsonString(m.group(1) ?? '');
      final a = _unescapeJsonString(m.group(2) ?? '');
      if (t.isNotEmpty && seen.add('$t::$a')) {
        tracks.add(ImportedTrackMeta(title: t, artist: a));
      }
    }

    return ParsedExternalPlaylist(name: name, tracks: tracks);
  }

  static Future<ImportedPlaylistResult> importFromUrl({
    required ImportPlatform platform,
    required String url,
    required MusicRepository repo,
    http.Client? client,
    void Function(int matched, int total, String status)? onProgress,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Please paste a playlist link first.');
    }

    if (platform == ImportPlatform.youtubeMusic) {
      final listId = extractYoutubePlaylistId(trimmed);
      if (listId == null) {
        throw const FormatException('Invalid YouTube or YouTube Music playlist link.');
      }
      onProgress?.call(0, 1, 'Loading YouTube playlist…');
      final browseId = listId.startsWith('VL') ? listId : 'VL$listId';
      final detail = await repo.collection(browseId);
      if (detail.songs.isEmpty) {
        throw const FormatException('No songs found in this playlist. Make sure it is public.');
      }
      onProgress?.call(detail.songs.length, detail.songs.length, 'Done');
      return ImportedPlaylistResult(
        name: detail.title.isNotEmpty ? detail.title : 'YouTube Playlist',
        songs: detail.songs,
        totalSourceTracks: detail.songs.length,
      );
    }

    final httpClient = client ?? http.Client();
    final ownClient = client == null;
    try {
      ParsedExternalPlaylist parsed;
      if (platform == ImportPlatform.spotify) {
        onProgress?.call(0, 1, 'Reading Spotify playlist…');
        var resolvedUrl = trimmed;
        var playlistId = extractSpotifyPlaylistId(resolvedUrl);
        if (playlistId == null &&
            (resolvedUrl.contains('spotify.link') ||
                resolvedUrl.contains('spoti.fi'))) {
          final resp = await httpClient
              .get(Uri.parse(resolvedUrl), headers: {'User-Agent': _browserUa})
              .timeout(const Duration(seconds: 12));
          resolvedUrl = resp.request?.url.toString() ?? resolvedUrl;
          playlistId = extractSpotifyPlaylistId(resolvedUrl);
        }
        if (playlistId == null) {
          throw const FormatException('Invalid Spotify playlist link.');
        }

        final embedResp = await httpClient
            .get(
              Uri.parse('https://open.spotify.com/embed/playlist/$playlistId'),
              headers: {'User-Agent': _browserUa},
            )
            .timeout(const Duration(seconds: 15));
        if (embedResp.statusCode != 200) {
          throw FormatException(
            'Could not load Spotify playlist (HTTP ${embedResp.statusCode}). Make sure it is public.',
          );
        }
        parsed = parseSpotifyEmbedHtml(embedResp.body);
      } else {
        onProgress?.call(0, 1, 'Reading Apple Music playlist…');
        final uri = Uri.tryParse(trimmed);
        if (uri == null || !uri.host.contains('music.apple.com')) {
          throw const FormatException('Invalid Apple Music playlist link.');
        }
        final resp = await httpClient
            .get(uri, headers: {'User-Agent': _browserUa})
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode != 200) {
          throw FormatException(
            'Could not load Apple Music playlist (HTTP ${resp.statusCode}). Make sure it is public.',
          );
        }
        parsed = parseAppleMusicHtml(resp.body);
      }

      if (parsed.tracks.isEmpty) {
        throw const FormatException(
          'No tracks found. Make sure the playlist is public and try again.',
        );
      }

      final tracks = parsed.tracks;
      final matchedSongs = <Song>[];
      final seenIds = <String>{};
      var processed = 0;

      const batchSize = 4;
      for (var i = 0; i < tracks.length; i += batchSize) {
        final end = (i + batchSize).clamp(0, tracks.length);
        final batch = tracks.sublist(i, end);
        final found = await Future.wait<Song?>(
          batch.map((t) async {
            final q = t.artist.isNotEmpty ? '${t.title} ${t.artist}' : t.title;
            try {
              final res = await repo.search(q, SearchFilter.songs);
              return res.songs.isNotEmpty ? res.songs.first : null;
            } catch (_) {
              return null;
            }
          }),
        );
        for (final s in found) {
          if (s != null && s.videoId.isNotEmpty && seenIds.add(s.videoId)) {
            matchedSongs.add(s);
          }
        }
        processed += batch.length;
        onProgress?.call(
          matchedSongs.length,
          tracks.length,
          'Matching songs ($processed/${tracks.length})…',
        );
      }

      if (matchedSongs.isEmpty) {
        throw const FormatException('Could not match any songs on YouTube Music.');
      }

      return ImportedPlaylistResult(
        name: parsed.name,
        songs: matchedSongs,
        totalSourceTracks: tracks.length,
      );
    } finally {
      if (ownClient) httpClient.close();
    }
  }

  static dynamic _digMap(dynamic root, List<String> path) {
    dynamic cur = root;
    for (final k in path) {
      if (cur is Map && cur.containsKey(k)) {
        cur = cur[k];
      } else {
        return null;
      }
    }
    return cur;
  }

  static String _unescapeJsonString(String raw) {
    try {
      return (jsonDecode('"$raw"') as String).trim();
    } catch (_) {
      return raw.trim();
    }
  }
}
