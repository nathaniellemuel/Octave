import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octave_mobile/core/download/download_manager.dart';
import 'package:octave_mobile/core/engine/youtube_engine.dart';
import 'package:octave_mobile/core/innertube/music_repository.dart';
import 'package:octave_mobile/core/innertube/transport.dart';
import 'package:octave_mobile/core/library/liked_songs_controller.dart';
import 'package:octave_mobile/core/library/playlists_controller.dart';
import 'package:octave_mobile/core/models/music_models.dart';
import 'package:octave_mobile/core/player/equalizer_controller.dart';
import 'package:octave_mobile/core/player/player_controller.dart';
import 'package:octave_mobile/core/search/search_history_controller.dart';
import 'package:octave_mobile/core/settings/settings_controller.dart';
import 'package:octave_mobile/core/stats/listening_stats_controller.dart';
import 'package:octave_mobile/core/theme/weather_theme_controller.dart';
import 'package:octave_mobile/core/update/update_controller.dart';
import 'package:octave_mobile/theme/app_theme.dart';
import 'package:octave_mobile/ui/home/home_page.dart';
import 'package:octave_mobile/ui/player/now_playing_page.dart';
import 'package:provider/provider.dart';

class _StubTransport implements InnerTubeTransport {
  @override
  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> body,
  ) async => {};
}

class _StubMusicRepository extends MusicRepository {
  _StubMusicRepository() : super(_StubTransport());

  @override
  Future<HomeFeed> homeFeed({
    String? moodParams,
    bool forceRefresh = false,
  }) async {
    final songs = List.generate(
      12,
      (i) => Song(
        videoId: 'vid_$i',
        title: 'A Very Long Track Title Number $i That Should Truncate Cleanly',
        artist: 'Artist Name $i',
        duration: const Duration(minutes: 3, seconds: 42),
        thumbnailUrl: '',
      ),
    );
    final collections = List.generate(
      6,
      (i) => MusicCollection(
        browseId: 'MPRE_$i',
        title: 'Album Collection Title $i Across Two Lines',
        subtitle: 'Album • Artist $i',
        thumbnailUrl: '',
        type: CollectionType.album,
      ),
    );
    return HomeFeed(
      chips: const [
        HomeChip(title: 'Relax', browseId: 'FEmusic_home', params: 'p1'),
        HomeChip(title: 'Energize', browseId: 'FEmusic_home', params: 'p2'),
        HomeChip(title: 'Focus', browseId: 'FEmusic_home', params: 'p3'),
      ],
      sections: [
        HomeSection(title: 'Trending', items: songs),
        HomeSection(title: 'New albums & singles', items: collections),
      ],
    );
  }
}

class _StubPlayerController extends PlayerController {
  _StubPlayerController(
    super.engine,
    super.repository, {
    super.stats,
    required this.stubQueue,
  });

  final List<Song> stubQueue;

  @override
  List<Song> get queue => stubQueue;

  @override
  Song? get current => stubQueue.isNotEmpty ? stubQueue.first : null;

  @override
  Duration get duration => const Duration(minutes: 4, seconds: 14);

  @override
  Duration get position => const Duration(seconds: 56);

  @override
  bool get playing => true;

  @override
  bool get buffering => false;
}

void main() {
  Future<void> pumpHome(WidgetTester tester, double textScale) async {
    final settings = SettingsController();
    final stats = ListeningStatsController();
    final engine = YouTubeEngine();
    final repo = _StubMusicRepository();
    final player = PlayerController(engine, repo, stats: stats);
    final downloads = DownloadManager(settings, engine: engine);
    final liked = LikedSongsController();
    final playlists = PlaylistsController();
    final searchHistory = SearchHistoryController();
    final updater = UpdateController();
    final equalizer = EqualizerController();
    final weatherTheme = WeatherThemeController();

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      player.dispose();
      engine.dispose();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: stats),
          ChangeNotifierProvider.value(value: engine),
          Provider<MusicRepository>.value(value: repo),
          ChangeNotifierProvider<PlayerController>.value(value: player),
          ChangeNotifierProvider.value(value: downloads),
          ChangeNotifierProvider.value(value: liked),
          ChangeNotifierProvider.value(value: playlists),
          ChangeNotifierProvider.value(value: searchHistory),
          ChangeNotifierProvider.value(value: updater),
          ChangeNotifierProvider.value(value: equalizer),
          ChangeNotifierProvider.value(value: weatherTheme),
        ],
        child: MaterialApp(
          theme: AppTheme.build(
            brightness: Brightness.light,
            useDynamicColor: false,
          ),
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: const HomePage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('HomePage renders without overflow at 1.0x text scale', (tester) async {
    await pumpHome(tester, 1.0);
    expect(find.text('Speed dial'), findsOneWidget);
    expect(find.text('Trending'), findsOneWidget);
    expect(find.byTooltip('Listening history'), findsOneWidget);
    expect(find.byTooltip('Statistics'), findsNothing);
    expect(find.byTooltip('Settings'), findsOneWidget);
  });

  testWidgets('HomePage renders without overflow at 1.2x text scale', (tester) async {
    await pumpHome(tester, 1.2);
    expect(find.text('Speed dial'), findsOneWidget);
    expect(find.text('Trending'), findsOneWidget);
  });

  testWidgets('NowPlayingPage renders without overflow on 360dp width with Queue (50)', (tester) async {
    final settings = SettingsController();
    final stats = ListeningStatsController();
    final engine = YouTubeEngine();
    final repo = _StubMusicRepository();
    final queueSongs = List.generate(
      50,
      (i) => Song(
        videoId: 'track_$i',
        title: i == 0 ? '505' : 'Track $i',
        artist: i == 0 ? 'Arctic Monkeys' : 'Artist $i',
        duration: const Duration(minutes: 4, seconds: 14),
        thumbnailUrl: '',
      ),
    );
    final player = _StubPlayerController(
      engine,
      repo,
      stats: stats,
      stubQueue: queueSongs,
    );
    final downloads = DownloadManager(settings, engine: engine);
    final liked = LikedSongsController();
    final playlists = PlaylistsController();
    final searchHistory = SearchHistoryController();
    final updater = UpdateController();
    final equalizer = EqualizerController();
    final weatherTheme = WeatherThemeController();

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      player.dispose();
      engine.dispose();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: stats),
          ChangeNotifierProvider.value(value: engine),
          Provider<MusicRepository>.value(value: repo),
          ChangeNotifierProvider<PlayerController>.value(value: player),
          ChangeNotifierProvider.value(value: downloads),
          ChangeNotifierProvider.value(value: liked),
          ChangeNotifierProvider.value(value: playlists),
          ChangeNotifierProvider.value(value: searchHistory),
          ChangeNotifierProvider.value(value: updater),
          ChangeNotifierProvider.value(value: equalizer),
          ChangeNotifierProvider.value(value: weatherTheme),
        ],
        child: MaterialApp(
          theme: AppTheme.build(
            brightness: Brightness.dark,
            useDynamicColor: false,
          ),
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(
              textScaler: const TextScaler.linear(1.15),
            ),
            child: child!,
          ),
          home: const NowPlayingPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('505'), findsOneWidget);
    expect(find.text('Queue (50)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
