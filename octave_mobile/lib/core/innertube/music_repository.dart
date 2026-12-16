import '../models/music_models.dart';
import 'transport.dart';
import 'ytm_parser.dart';

enum SearchFilter { songs, albums, playlists }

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

    final results = await Future.wait([homeFuture, exploreFuture]);
    final homeJson = results[0]!;
    final exploreJson = results[1];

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

  Future<SearchResults> search(String query, SearchFilter filter) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const SearchResults();
    final params = switch (filter) {
      SearchFilter.songs => _songsParams,
      SearchFilter.albums => _albumsParams,
      SearchFilter.playlists => _playlistsParams,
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
}
