import '../models/music_models.dart';

class YtmParser {
  static dynamic dig(dynamic root, List<Object> path) {
    dynamic current = root;
    for (final segment in path) {
      if (current == null) return null;
      if (segment is String && current is Map) {
        current = current[segment];
      } else if (segment is int && current is List) {
        if (segment < 0 || segment >= current.length) return null;
        current = current[segment];
      } else {
        return null;
      }
    }
    return current;
  }

  static List<Map<String, dynamic>> findAll(dynamic root, String key) {
    final results = <Map<String, dynamic>>[];
    void walk(dynamic node) {
      if (node is Map) {
        if (node.containsKey(key) && node[key] is Map) {
          results.add(Map<String, dynamic>.from(node[key] as Map));
        }
        for (final value in node.values) {
          walk(value);
        }
      } else if (node is List) {
        for (final item in node) {
          walk(item);
        }
      }
    }

    walk(root);
    return results;
  }

  static String _joinRuns(dynamic runsObj) {
    if (runsObj is! List) return '';
    final buf = StringBuffer();
    for (final run in runsObj) {
      if (run is Map && run['text'] is String) {
        buf.write(run['text'] as String);
      }
    }
    return buf.toString().trim();
  }

  static String _lastThumb(dynamic thumbRoot) {
    final thumbnails = dig(thumbRoot, [
      'musicThumbnailRenderer',
      'thumbnail',
      'thumbnails',
    ]);
    if (thumbnails is List && thumbnails.isNotEmpty) {
      final last = thumbnails.last;
      if (last is Map && last['url'] is String) {
        return last['url'] as String;
      }
    }
    final direct = dig(thumbRoot, ['thumbnails']);
    if (direct is List && direct.isNotEmpty) {
      final last = direct.last;
      if (last is Map && last['url'] is String) {
        return last['url'] as String;
      }
    }
    return '';
  }

  static Duration? parseDuration(String raw) {
    final trimmed = raw.trim();
    if (!RegExp(r'^\d+(:\d{2}){1,2}$').hasMatch(trimmed)) return null;
    final parts = trimmed.split(':').map(int.tryParse).toList();
    if (parts.any((e) => e == null)) return null;
    if (parts.length == 2) {
      return Duration(minutes: parts[0]!, seconds: parts[1]!);
    }
    if (parts.length == 3) {
      return Duration(hours: parts[0]!, minutes: parts[1]!, seconds: parts[2]!);
    }
    return null;
  }

  static CollectionType _collectionTypeFromPageType(String? pageType, String browseId) {
    if (pageType == 'MUSIC_PAGE_TYPE_ALBUM' || browseId.startsWith('MPRE')) {
      return CollectionType.album;
    }
    if (pageType == 'MUSIC_PAGE_TYPE_ARTIST' || browseId.startsWith('UC')) {
      return CollectionType.artist;
    }
    return CollectionType.playlist;
  }

  static Song? _parseResponsiveSong(
    Map<String, dynamic> renderer, {
    String? fallbackAlbum,
    String? fallbackThumb,
  }) {
    final flexColumns = renderer['flexColumns'];
    if (flexColumns is! List || flexColumns.isEmpty) return null;

    final title = _joinRuns(
      dig(flexColumns[0], [
        'musicResponsiveListItemFlexColumnRenderer',
        'text',
        'runs',
      ]),
    );
    if (title.isEmpty) return null;

    String? videoId = dig(renderer, ['playlistItemData', 'videoId']) as String?;
    videoId ??= dig(renderer, [
      'overlay',
      'musicItemThumbnailOverlayRenderer',
      'content',
      'musicPlayButtonRenderer',
      'playNavigationEndpoint',
      'watchEndpoint',
      'videoId',
    ]) as String?;
    videoId ??= dig(flexColumns[0], [
      'musicResponsiveListItemFlexColumnRenderer',
      'text',
      'runs',
      0,
      'navigationEndpoint',
      'watchEndpoint',
      'videoId',
    ]) as String?;

    if (videoId == null || videoId.isEmpty) return null;

    final artists = <String>[];
    String? album = fallbackAlbum;
    String? albumId;
    Duration? duration;

    if (flexColumns.length > 1) {
      final subtitleRuns = dig(flexColumns[1], [
        'musicResponsiveListItemFlexColumnRenderer',
        'text',
        'runs',
      ]);
      if (subtitleRuns is List) {
        final fallbackCandidates = <String>[];
        for (final run in subtitleRuns) {
          if (run is! Map) continue;
          final text = (run['text'] as String? ?? '').trim();
          if (text.isEmpty || text == '•' || text == '&' || text == ',') {
            continue;
          }
          final parsedDur = parseDuration(text);
          if (parsedDur != null) {
            duration ??= parsedDur;
            continue;
          }
          final pageType = dig(run, [
            'navigationEndpoint',
            'browseEndpoint',
            'browseEndpointContextSupportedConfigs',
            'browseEndpointContextMusicConfig',
            'pageType',
          ]) as String?;
          final browseId = dig(run, [
            'navigationEndpoint',
            'browseEndpoint',
            'browseId',
          ]) as String?;

          if (pageType == 'MUSIC_PAGE_TYPE_ARTIST' ||
              pageType == 'MUSIC_PAGE_TYPE_PODCAST_SHOW_DETAIL_PAGE' ||
              (browseId != null && browseId.startsWith('MPSP'))) {
            artists.add(text);
          } else if (pageType == 'MUSIC_PAGE_TYPE_ALBUM') {
            album = text;
            albumId = browseId;
          } else {
            final lower = text.toLowerCase();
            if (lower != 'song' &&
                lower != 'video' &&
                !lower.contains('plays') &&
                !lower.contains('views')) {
              fallbackCandidates.add(text);
            }
          }
        }
        if (artists.isEmpty && fallbackCandidates.isNotEmpty) {
          artists.add(fallbackCandidates.first);
        }
      }
    }

    if (duration == null) {
      final fixedColumns = renderer['fixedColumns'];
      if (fixedColumns is List) {
        for (final col in fixedColumns) {
          final text = _joinRuns(
            dig(col, [
              'musicResponsiveListItemFixedColumnRenderer',
              'text',
              'runs',
            ]),
          );
          final parsed = parseDuration(text);
          if (parsed != null) {
            duration = parsed;
            break;
          }
        }
      }
    }

    var thumb = _lastThumb(renderer['thumbnail']);
    if (thumb.isEmpty && fallbackThumb != null) {
      thumb = fallbackThumb;
    }

    return Song(
      videoId: videoId,
      title: title,
      artist: artists.isEmpty ? 'Unknown Artist' : artists.join(', '),
      album: album,
      albumId: albumId,
      duration: duration,
      thumbnailUrl: thumb,
    );
  }

  static MusicCollection? _parseResponsiveCollection(Map<String, dynamic> renderer) {
    final browseId = dig(renderer, [
      'navigationEndpoint',
      'browseEndpoint',
      'browseId',
    ]) as String?;
    if (browseId == null || browseId.isEmpty) return null;

    final flexColumns = renderer['flexColumns'];
    if (flexColumns is! List || flexColumns.isEmpty) return null;

    final title = _joinRuns(
      dig(flexColumns[0], [
        'musicResponsiveListItemFlexColumnRenderer',
        'text',
        'runs',
      ]),
    );
    if (title.isEmpty) return null;

    final subtitle = flexColumns.length > 1
        ? _joinRuns(
            dig(flexColumns[1], [
              'musicResponsiveListItemFlexColumnRenderer',
              'text',
              'runs',
            ]),
          )
        : '';

    final pageType = dig(renderer, [
      'navigationEndpoint',
      'browseEndpoint',
      'browseEndpointContextSupportedConfigs',
      'browseEndpointContextMusicConfig',
      'pageType',
    ]) as String?;

    final thumb = _lastThumb(renderer['thumbnail']);

    return MusicCollection(
      browseId: browseId,
      title: title,
      subtitle: subtitle,
      thumbnailUrl: thumb,
      type: _collectionTypeFromPageType(pageType, browseId),
    );
  }

  static Object? _parseTwoRowItem(Map<String, dynamic> renderer) {
    final title = _joinRuns(dig(renderer, ['title', 'runs']));
    if (title.isEmpty) return null;
    final subtitle = _joinRuns(dig(renderer, ['subtitle', 'runs']));
    final thumb = _lastThumb(renderer['thumbnailRenderer']);

    final videoId = dig(renderer, [
      'navigationEndpoint',
      'watchEndpoint',
      'videoId',
    ]) as String?;
    if (videoId != null && videoId.isNotEmpty) {
      final cleanedArtist = _extractArtistFromSubtitle(subtitle);
      return Song(
        videoId: videoId,
        title: title,
        artist: cleanedArtist,
        thumbnailUrl: thumb,
      );
    }

    final browseId = dig(renderer, [
      'navigationEndpoint',
      'browseEndpoint',
      'browseId',
    ]) as String?;
    if (browseId != null && browseId.isNotEmpty) {
      final pageType = dig(renderer, [
        'navigationEndpoint',
        'browseEndpoint',
        'browseEndpointContextSupportedConfigs',
        'browseEndpointContextMusicConfig',
        'pageType',
      ]) as String?;
      return MusicCollection(
        browseId: browseId,
        title: title,
        subtitle: subtitle,
        thumbnailUrl: thumb,
        type: _collectionTypeFromPageType(pageType, browseId),
      );
    }
    return null;
  }

  static String _extractArtistFromSubtitle(String subtitle) {
    if (subtitle.isEmpty) return 'Unknown Artist';
    final parts = subtitle
        .split('•')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    for (final part in parts) {
      final lower = part.toLowerCase();
      if (lower == 'song' ||
          lower == 'video' ||
          lower == 'single' ||
          lower.contains('plays') ||
          lower.contains('views')) {
        continue;
      }
      return part;
    }
    return parts.isNotEmpty ? parts.first : 'Unknown Artist';
  }

  static List<HomeChip> parseHomeChips(Map<String, dynamic> json) {
    final renderers = findAll(json, 'chipCloudChipRenderer');
    final chips = <HomeChip>[];
    final seen = <String>{};

    for (final r in renderers) {
      final title = _joinRuns(dig(r, ['text', 'runs']));
      final browseId = dig(r, [
        'navigationEndpoint',
        'browseEndpoint',
        'browseId',
      ]) as String?;
      final params = dig(r, [
        'navigationEndpoint',
        'browseEndpoint',
        'params',
      ]) as String?;

      if (title.isNotEmpty &&
          browseId != null &&
          browseId.isNotEmpty &&
          seen.add(title)) {
        chips.add(HomeChip(title: title, browseId: browseId, params: params));
      }
    }
    return chips;
  }

  static HomeFeed parseHomeFeed(Map<String, dynamic> json) {
    return HomeFeed(
      chips: parseHomeChips(json),
      sections: parseHome(json),
    );
  }

  static List<HomeSection> parseHome(Map<String, dynamic> json) {
    final shelves = findAll(json, 'musicCarouselShelfRenderer');
    final sections = <HomeSection>[];

    for (final shelf in shelves) {
      final title = _joinRuns(
        dig(shelf, [
          'header',
          'musicCarouselShelfBasicHeaderRenderer',
          'title',
          'runs',
        ]),
      );
      final contents = shelf['contents'];
      if (contents is! List || contents.isEmpty) continue;

      final items = <Object>[];
      for (final entry in contents) {
        if (entry is! Map) continue;
        if (entry['musicTwoRowItemRenderer'] is Map) {
          final parsed = _parseTwoRowItem(
            Map<String, dynamic>.from(entry['musicTwoRowItemRenderer'] as Map),
          );
          if (parsed != null) items.add(parsed);
        } else if (entry['musicResponsiveListItemRenderer'] is Map) {
          final song = _parseResponsiveSong(
            Map<String, dynamic>.from(
              entry['musicResponsiveListItemRenderer'] as Map,
            ),
          );
          if (song != null) items.add(song);
        }
      }

      if (items.isNotEmpty) {
        sections.add(
          HomeSection(
            title: title.isEmpty ? 'Recommended' : title,
            items: items,
          ),
        );
      }
    }

    return sections;
  }

  static List<Song> parseSearchSongs(Map<String, dynamic> json) {
    final renderers = findAll(json, 'musicResponsiveListItemRenderer');
    final songs = <Song>[];
    final seen = <String>{};
    for (final r in renderers) {
      final song = _parseResponsiveSong(r);
      if (song != null && seen.add(song.videoId)) {
        songs.add(song);
      }
    }
    return songs;
  }

  static List<MusicCollection> parseSearchCollections(
    Map<String, dynamic> json,
  ) {
    final renderers = findAll(json, 'musicResponsiveListItemRenderer');
    final items = <MusicCollection>[];
    final seen = <String>{};
    for (final r in renderers) {
      final col = _parseResponsiveCollection(r);
      if (col != null && seen.add(col.browseId)) {
        items.add(col);
      }
    }
    return items;
  }

  static List<String> parseSuggestions(Map<String, dynamic> json) {
    final renderers = findAll(json, 'searchSuggestionRenderer');
    final out = <String>[];
    final seen = <String>{};
    for (final r in renderers) {
      final text = _joinRuns(dig(r, ['suggestion', 'runs']));
      if (text.isNotEmpty && seen.add(text)) {
        out.add(text);
      }
    }
    return out;
  }

  static CollectionDetail parseCollection(
    String browseId,
    Map<String, dynamic> json,
  ) {
    String title = 'Collection';
    String subtitle = '';
    String thumb = '';

    final responsiveHeaders = findAll(json, 'musicResponsiveHeaderRenderer');
    if (responsiveHeaders.isNotEmpty) {
      final h = responsiveHeaders.first;
      title = _joinRuns(dig(h, ['title', 'runs']));
      final strapline = _joinRuns(dig(h, ['straplineTextOne', 'runs']));
      final sub = _joinRuns(dig(h, ['subtitle', 'runs']));
      subtitle = [strapline, sub].where((s) => s.isNotEmpty).join(' • ');
      thumb = _lastThumb(h['thumbnail']);
    } else {
      final detailHeaders = findAll(json, 'musicDetailHeaderRenderer');
      if (detailHeaders.isNotEmpty) {
        final h = detailHeaders.first;
        title = _joinRuns(dig(h, ['title', 'runs']));
        subtitle = _joinRuns(dig(h, ['subtitle', 'runs']));
        thumb = _lastThumb(h['thumbnail']);
      }
    }

    final secondary = dig(json, [
      'contents',
      'twoColumnBrowseResultsRenderer',
      'secondaryContents',
    ]);
    final trackRoot = secondary ?? json;
    final renderers = findAll(trackRoot, 'musicResponsiveListItemRenderer');

    final isAlbum = browseId.startsWith('MPRE');
    final songs = <Song>[];
    final seen = <String>{};
    for (final r in renderers) {
      final song = _parseResponsiveSong(
        r,
        fallbackAlbum: isAlbum ? title : null,
        fallbackThumb: thumb,
      );
      if (song != null && seen.add(song.videoId)) {
        songs.add(song);
      }
    }

    return CollectionDetail(
      browseId: browseId,
      title: title.isEmpty ? 'Collection' : title,
      subtitle: subtitle,
      thumbnailUrl: thumb,
      songs: songs,
    );
  }

  static List<Song> parseRadio(Map<String, dynamic> json) {
    final songs = <Song>[];
    final seen = <String>{};

    void addPanelVideo(Map<String, dynamic> r) {
      final videoId = r['videoId'] as String?;
      if (videoId == null || videoId.isEmpty || !seen.add(videoId)) return;
      final title = _joinRuns(dig(r, ['title', 'runs']));
      if (title.isEmpty) return;
      final bylineRuns = dig(r, ['longBylineText', 'runs']) ??
          dig(r, ['shortBylineText', 'runs']);
      String artist = 'Unknown Artist';
      if (bylineRuns is List && bylineRuns.isNotEmpty) {
        final first = bylineRuns.first;
        if (first is Map && first['text'] is String) {
          artist = (first['text'] as String).trim();
        }
      }
      final lengthText = _joinRuns(dig(r, ['lengthText', 'runs']));
      final duration = parseDuration(lengthText);
      final thumb = _lastThumb(r['thumbnail']);
      songs.add(
        Song(
          videoId: videoId,
          title: title,
          artist: artist,
          duration: duration,
          thumbnailUrl: thumb,
        ),
      );
    }

    final wrappers = findAll(json, 'playlistPanelVideoWrapperRenderer');
    for (final w in wrappers) {
      final primary = dig(w, ['primaryRenderer', 'playlistPanelVideoRenderer']);
      if (primary is Map) {
        addPanelVideo(Map<String, dynamic>.from(primary));
      }
    }

    final direct = findAll(json, 'playlistPanelVideoRenderer');
    for (final r in direct) {
      addPanelVideo(r);
    }

    return songs;
  }

  static String? parseLyricsBrowseId(Map<String, dynamic> json) {
    final tabs = findAll(json, 'tabRenderer');
    for (final tab in tabs) {
      final browseId = dig(tab, [
        'endpoint',
        'browseEndpoint',
        'browseId',
      ]) as String?;
      if (browseId != null && browseId.startsWith('MPLY')) {
        return browseId;
      }
    }
    return null;
  }

  static String? parsePlainLyrics(Map<String, dynamic> json) {
    final shelves = findAll(json, 'musicDescriptionShelfRenderer');
    for (final shelf in shelves) {
      final text = _joinRuns(dig(shelf, ['description', 'runs']));
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  static TrackMeta? parseTrackMeta(
    String targetVideoId,
    Map<String, dynamic> nextJson,
  ) {
    final candidates = <Map<String, dynamic>>[];
    for (final w in findAll(nextJson, 'playlistPanelVideoWrapperRenderer')) {
      final primary = dig(w, ['primaryRenderer', 'playlistPanelVideoRenderer']);
      if (primary is Map) {
        candidates.add(Map<String, dynamic>.from(primary));
      }
    }
    candidates.addAll(findAll(nextJson, 'playlistPanelVideoRenderer'));

    Map<String, dynamic>? matched;
    for (final r in candidates) {
      if (r['videoId'] == targetVideoId) {
        matched = r;
        break;
      }
    }
    matched ??= candidates.isNotEmpty ? candidates.first : null;
    if (matched == null) return null;

    String? album;
    String? year;
    final bylineRuns = dig(matched, ['longBylineText', 'runs']);
    if (bylineRuns is List) {
      final yearRe = RegExp(r'^(19|20)\d{2}$');
      for (final run in bylineRuns) {
        if (run is! Map) continue;
        final text = (run['text'] as String? ?? '').trim();
        if (text.isEmpty || text == '•' || text == '&' || text == ',') continue;
        final browseId = dig(run, [
          'navigationEndpoint',
          'browseEndpoint',
          'browseId',
        ]) as String?;
        if (browseId != null && browseId.startsWith('MPRE')) {
          album = text;
        } else if (yearRe.hasMatch(text)) {
          year = text;
        }
      }
    }
    final lengthText = _joinRuns(dig(matched, ['lengthText', 'runs']));
    final duration = parseDuration(lengthText);
    if (album == null && year == null && duration == null) return null;
    return TrackMeta(album: album, year: year, duration: duration);
  }
}

class TrackMeta {
  const TrackMeta({
    this.album,
    this.year,
    this.duration,
  });

  final String? album;
  final String? year;
  final Duration? duration;
}
