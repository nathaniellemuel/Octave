import '../models/music_models.dart';
import 'transport.dart';
import 'ytm_parser.dart';

enum SearchFilter { songs, albums, playlists, podcasts }

class SearchResults {
  const SearchResults({
    this.songs = const [],
    this.collections = const [],
  });

  final List<Song> songs;
  final List<MusicCollection> collections;

  bool get isEmpty => songs.isEmpty && collections.isEmpty;
}

class MusicRepository {
  MusicRepository(this._transport);

  final InnerTubeTransport _transport;
  HomeFeed? _homeFeedCache;
  DateTime? _homeCacheTime;

  static const _songsParams = 'EgWKAQIIAWoMEA4QChADEAQQCRAF';
  static const _albumsParams = 'EgWKAQIYAWoMEA4QChADEAQQCRAF';
  static const _playlistsParams = 'EgeKAQQoADgBagwQDhAKEAMQBBAJEAU=';
  static const _podcastsParams = 'EgWKAQJIAWoMEA4QChADEAQQCRAF';

  Future<List<HomeSection>> home({bool forceRefresh = false}) async {
    final feed = await homeFeed(forceRefresh: forceRefresh);
    return feed.sections;
  }

  Future<HomeFeed> homeFeed({
    String? moodParams,
    bool forceRefresh = false,
  }) async {
    final now = DateTime.now();
    if (moodParams == null &&
        !forceRefresh &&
        _homeFeedCache != null &&
        _homeCacheTime != null &&
        now.difference(_homeCacheTime!) < const Duration(minutes: 10)) {
      return _homeFeedCache!;
    }

    if (moodParams != null) {
      final json = await _transport.post('browse', {
        'browseId': 'FEmusic_home',
        'params': moodParams,
      });
      final parsed = YtmParser.parseHomeFeed(json);
      return HomeFeed(
        chips: parsed.chips.isNotEmpty
            ? parsed.chips
            : (_homeFeedCache?.chips ?? const []),
        sections: parsed.sections,
      );
    }

    final homeFuture = _transport.post('browse', {'browseId': 'FEmusic_home'});
    final exploreFuture = _transport
        .post('browse', {'browseId': 'FEmusic_explore'})
        .then<Map<String, dynamic>?>((v) => v)
        .catchError((_) => null);
    final europeTrendingFuture = _fetchEuropeTrending();

    final results = await Future.wait<Object?>([
      homeFuture,
      exploreFuture,
      europeTrendingFuture,
    ]);
    final homeJson = results[0] as Map<String, dynamic>;
    final exploreJson = results[1] as Map<String, dynamic>?;
    final europeTrending = results[2] as HomeSection?;

    final homeParsed = YtmParser.parseHomeFeed(homeJson);
    final exploreSections = exploreJson != null
        ? YtmParser.parseHome(exploreJson)
        : const <HomeSection>[];

    final merged = <HomeSection>[];
    final seenTitles = <String>{};

    void addUnique(HomeSection s) {
      if (s.items.isEmpty) return;
      final key = s.title.toLowerCase().trim();
      if (seenTitles.add(key)) {
        merged.add(s);
      }
    }

    if (europeTrending != null) {
      addUnique(europeTrending);
    }
    for (final s in exploreSections.where((s) => s.isSongList)) {
      addUnique(s);
    }
    for (final s in homeParsed.sections.where((s) => s.isSongList)) {
      addUnique(s);
    }
    for (final s in exploreSections.where(
      (s) => !s.isSongList && s.title.toLowerCase().contains('album'),
    )) {
      addUnique(s);
    }
    for (final s in homeParsed.sections) {
      addUnique(s);
    }
    for (final s in exploreSections) {
      addUnique(s);
    }

    final feed = HomeFeed(chips: homeParsed.chips, sections: merged);
    if (merged.isNotEmpty) {
      _homeFeedCache = feed;
      _homeCacheTime = now;
    }
    return feed;
  }

  Future<HomeSection?> _fetchEuropeTrending() async {
    try {
      final chartsJson = await _transport.post('browse', {
        'browseId': 'FEmusic_charts',
        'formData': {
          'selectedValues': ['GB'],
        },
      });
      final sections = YtmParser.parseHome(chartsJson);
      final collections = sections
          .expand((s) => s.items)
          .whereType<MusicCollection>()
          .where((c) => c.browseId.isNotEmpty)
          .toList();
      if (collections.isEmpty) return null;

      MusicCollection? target;
      for (final c in collections) {
        if (c.title.toLowerCase().contains('trending')) {
          target = c;
          break;
        }
      }
      target ??= collections.firstWhere(
        (c) => c.title.toLowerCase().contains('daily top'),
        orElse: () => collections.first,
      );

      final detail = await collection(target.browseId);
      if (detail.songs.isEmpty) return null;
      return HomeSection(
        title: 'Trending',
        items: detail.songs.take(20).toList(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<SearchResults> search(String query, SearchFilter filter) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const SearchResults();
    if (filter == SearchFilter.podcasts) {
      final json = await _transport.post('search', {
        'query': trimmed,
        'params': _podcastsParams,
      });
      var songs = YtmParser.parseSearchSongs(json);
      if (songs.isEmpty) {
        final fallback = await _transport.post('search', {
          'query': '$trimmed podcast',
          'params': _podcastsParams,
        });
        songs = YtmParser.parseSearchSongs(fallback);
      }
      return SearchResults(songs: songs);
    }
    final params = switch (filter) {
      SearchFilter.songs => _songsParams,
      SearchFilter.albums => _albumsParams,
      SearchFilter.playlists => _playlistsParams,
      SearchFilter.podcasts => _podcastsParams,
    };
    final json = await _transport.post('search', {
      'query': trimmed,
      'params': params,
    });
    if (filter == SearchFilter.songs) {
      return SearchResults(songs: YtmParser.parseSearchSongs(json));
    }
    return SearchResults(collections: YtmParser.parseSearchCollections(json));
  }

  Future<List<String>> suggestions(String input) async {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return const [];
    final json = await _transport.post('music/get_search_suggestions', {
      'input': trimmed,
    });
    return YtmParser.parseSuggestions(json);
  }

  Future<CollectionDetail> collection(String browseId) async {
    final json = await _transport.post('browse', {'browseId': browseId});
    return YtmParser.parseCollection(browseId, json);
  }

  Future<List<Song>> radio(String videoId) async {
    final json = await _transport.post('next', {
      'videoId': videoId,
      'playlistId': 'RDAMVM$videoId',
      'isAudioOnly': true,
    });
    return YtmParser.parseRadio(json);
  }

  Future<String?> lyrics(String videoId) async {
    final nextJson = await _transport.post('next', {
      'videoId': videoId,
      'isAudioOnly': true,
    });
    final browseId = YtmParser.parseLyricsBrowseId(nextJson);
    if (browseId == null || browseId.isEmpty) return null;
    final browseJson = await _transport.post('browse', {'browseId': browseId});
    return YtmParser.parsePlainLyrics(browseJson);
  }

  Future<TrackMeta?> trackMeta(String videoId) async {
    if (videoId.isEmpty) return null;
    try {
      final nextJson = await _transport.post('next', {
        'videoId': videoId,
        'isAudioOnly': true,
      });
      return YtmParser.parseTrackMeta(videoId, nextJson);
    } catch (_) {
      return null;
    }
  }
}
