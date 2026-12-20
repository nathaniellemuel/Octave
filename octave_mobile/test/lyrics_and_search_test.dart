import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:octave_mobile/core/engine/youtube_engine.dart';
import 'package:octave_mobile/core/innertube/music_repository.dart';
import 'package:octave_mobile/core/innertube/transport.dart';
import 'package:octave_mobile/core/innertube/ytm_parser.dart';
import 'package:octave_mobile/core/library/playlist_importer.dart';
import 'package:octave_mobile/core/lyrics/lyrics_service.dart';
import 'package:octave_mobile/core/models/music_models.dart';
import 'package:octave_mobile/core/player/equalizer_controller.dart';
import 'package:octave_mobile/core/player/player_controller.dart';
import 'package:octave_mobile/core/search/search_history_controller.dart';
import 'package:octave_mobile/core/settings/settings_controller.dart';
import 'package:octave_mobile/core/settings/storage_manager.dart';
import 'package:octave_mobile/core/stats/listening_stats_controller.dart';
import 'package:octave_mobile/core/theme/weather_theme_controller.dart';
import 'package:octave_mobile/core/update/update_controller.dart';
import 'package:octave_mobile/ui/history/history_page.dart';
import 'package:octave_mobile/ui/share/share_studio_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LyricsService', () {
    test('cleanTitle strips official video / lyrics decorators', () {
      expect(
        LyricsService.cleanTitle('Earrings (Official Music Video)'),
        'Earrings',
      );
      expect(
        LyricsService.cleanTitle('Night Changes [Lyrics] (HD)'),
        'Night Changes',
      );
      expect(
        LyricsService.cleanTitle('Song Name (feat. Someone)'),
        'Song Name',
      );
    });

    test('cleanArtist extracts primary artist across delimiters', () {
      expect(
        LyricsService.cleanArtist('ELEVATION RHYTHM & Josiah Queen'),
        'ELEVATION RHYTHM',
      );
      expect(
        LyricsService.cleanArtist('Artist A, Artist B feat. C'),
        'Artist A',
      );
      expect(
        LyricsService.cleanArtist('The Weeknd - Topic'),
        'The Weeknd',
      );
    });

    test('pickBestLrcCandidate rejects wrong artist and duration mismatch', () {
      final candidates = [
        {
          'trackName': 'Amazing',
          'artistName': 'Completely Different Artist',
          'duration': 263.0,
          'syncedLyrics': '[00:01.00]Wrong artist',
        },
        {
          'trackName': 'AMAZING!',
          'artistName': 'ELEVATION RHYTHM, Josiah Queen',
          'duration': 180.0,
          'syncedLyrics': '[00:01.00]Too short',
        },
        {
          'trackName': 'AMAZING!',
          'artistName': 'ELEVATION RHYTHM & Josiah Queen',
          'duration': 262.0,
          'syncedLyrics': '[00:07.04]I was headed for hell until He rescued me',
        },
      ];

      final best = LyricsService.pickBestLrcCandidate(
        candidates,
        targetTitle: 'AMAZING!',
        targetArtist: 'ELEVATION RHYTHM & Josiah Queen',
        durationSeconds: 263,
      );
      expect(best, isNotNull);
      expect(best!['duration'], 262.0);
    });

    test('strips bilingual duplicate-timestamp translations and prefers clean LRC', () {
      const bilingual = '''
[00:07.04]I was headed for hell until He rescued me
[00:07.04]Eu estava indo para o inferno até que Ele me resgatou
[00:10.73]I was stuck in my shame, but now, I've been set free
[00:10.73]Eu estava preso na minha vergonha, mas agora fui libertado
''';
      const clean = '''
[00:07.04]I was headed for hell until He rescued me
[00:10.73]I was stuck in my shame, but now, I've been set free
''';

      expect(LyricsService.duplicateTimestampRatio(bilingual), greaterThan(0.45));
      expect(LyricsService.duplicateTimestampRatio(clean), 0.0);

      final deduped = LyricsService.parseLrc(bilingual);
      expect(deduped.length, 2);
      expect(deduped[0].text, 'I was headed for hell until He rescued me');
      expect(deduped[1].text, "I was stuck in my shame, but now, I've been set free");

      final picked = LyricsService.pickBestLrcCandidate(
        [
          {
            'id': 1,
            'trackName': 'AMAZING!',
            'artistName': 'ELEVATION RHYTHM',
            'duration': 263.0,
            'syncedLyrics': bilingual,
          },
          {
            'id': 2,
            'trackName': 'AMAZING!',
            'artistName': 'ELEVATION RHYTHM',
            'duration': 263.0,
            'syncedLyrics': clean,
          },
        ],
        targetTitle: 'AMAZING!',
        targetArtist: 'ELEVATION RHYTHM',
        durationSeconds: 263,
      );
      expect(picked?['id'], 2);
    });

    test('parseLrc parses timestamps, sorts lines, and resolves active index', () {
      const sample = '''
[00:12.50]First line
[00:05.00]Intro line
[00:20.10][00:40.00]Chorus line
''';
      final lines = LyricsService.parseLrc(sample);
      expect(lines.length, 4);
      expect(lines[0].text, 'Intro line');
      expect(lines[0].timestamp, const Duration(seconds: 5));
      expect(lines[1].text, 'First line');
      expect(lines[1].timestamp, const Duration(seconds: 12, milliseconds: 500));
      expect(lines[2].text, 'Chorus line');
      expect(lines[3].timestamp, const Duration(seconds: 40));

      final result = LyricsResult(lines: lines, isSynced: true, source: 'LRCLIB');
      expect(result.activeIndexAt(const Duration(seconds: 2)), -1);
      expect(result.activeIndexAt(const Duration(seconds: 5)), 0);
      expect(result.activeIndexAt(const Duration(seconds: 15)), 1);
      expect(result.activeIndexAt(const Duration(seconds: 45)), 3);
    });
  });

  group('SearchHistoryController', () {
    test('adds, deduplicates case-insensitively, removes, and persists', () async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = SearchHistoryController();
      await ctrl.load();

      await ctrl.add('Malcolm Todd');
      await ctrl.add('Frank Ocean');
      await ctrl.add('malcolm todd');

      expect(ctrl.queries, ['malcolm todd', 'Frank Ocean']);

      await ctrl.remove('Frank Ocean');
      expect(ctrl.queries, ['malcolm todd']);

      final reloaded = SearchHistoryController();
      await reloaded.load();
      expect(reloaded.queries, ['malcolm todd']);

      await reloaded.clear();
      expect(reloaded.queries, isEmpty);
    });

    test('tracks recent songs played from search with dedupe and persistence', () async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = SearchHistoryController();
      await ctrl.load();

      const s1 = Song(videoId: 'v1', title: 'Love', artist: 'Keyshia Cole', thumbnailUrl: '');
      const s2 = Song(videoId: 'v2', title: 'Earrings', artist: 'Malcolm Todd', thumbnailUrl: '');

      await ctrl.addRecentSong(s1);
      await ctrl.addRecentSong(s2);
      await ctrl.addRecentSong(s1);

      expect(ctrl.recentSongs.map((s) => s.videoId).toList(), ['v1', 'v2']);

      final reloaded = SearchHistoryController();
      await reloaded.load();
      expect(reloaded.recentSongs.map((s) => s.videoId).toList(), ['v1', 'v2']);

      await reloaded.clearRecentSongs();
      expect(reloaded.recentSongs, isEmpty);
    });
  });

  group('ListeningStatsController Wrapped helpers', () {
    test('computes hourly counts, streak, session duration, and biggest day', () async {
      SharedPreferences.setMockInitialValues({});
      final stats = ListeningStatsController();
      const s = Song(videoId: 's1', title: 'Track', artist: 'Artist', thumbnailUrl: '');

      await stats.recordPlay(s, listenedSeconds: 200, timestamp: DateTime(2026, 12, 9, 19, 0));
      await stats.recordPlay(s, listenedSeconds: 220, timestamp: DateTime(2026, 12, 9, 19, 10));
      await stats.recordPlay(s, listenedSeconds: 180, timestamp: DateTime(2026, 12, 10, 14, 0));

      final hourly = stats.hourlyPlayCounts(StatsRange.year, now: DateTime(2026, 12, 16));
      expect(hourly[19], 2);
      expect(hourly[14], 1);
      expect(stats.peakHourPlayCount(StatsRange.year, now: DateTime(2026, 12, 16)), 2);

      final streak = stats.longestStreak(2026);
      expect(streak.days, 2);
      expect(streak.start, DateTime(2026, 12, 9));
      expect(streak.end, DateTime(2026, 12, 10));

      expect(stats.longestSessionSeconds(2026), 420);

      final biggest = stats.biggestDay(2026);
      expect(biggest.date, DateTime(2026, 12, 9));
      expect(biggest.plays, 2);
    });
  });

  group('MusicRepository Europe Trending', () {
    test('uses UK charts Trending playlist over local explore Trending', () async {
      final repo = MusicRepository(_FakeChartsTransport());
      final feed = await repo.homeFeed(forceRefresh: true);
      final trending = feed.sections.firstWhere((s) => s.title == 'Trending');
      final firstSong = trending.items.first as Song;
      expect(firstSong.videoId, 'uk_vid_1');
      expect(firstSong.title, 'UK Hit Track');
    });
  });

  group('PlayerController downloaded queue wrap-around', () {
    test('next() on last downloaded song wraps back to index 0', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('com.ryanheise.just_audio.methods');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => <String, dynamic>{});
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final tmpDir = await Directory.systemTemp.createTemp('octave_local_test');
      final f1 = File('${tmpDir.path}/s1.m4a')..writeAsBytesSync([0]);
      final f2 = File('${tmpDir.path}/s2.m4a')..writeAsBytesSync([0]);
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final engine = YouTubeEngine();
      final repo = MusicRepository(_FakeChartsTransport());
      final player = PlayerController(engine, repo);
      addTearDown(() {
        player.dispose();
        engine.dispose();
      });

      final songs = [
        Song(
          videoId: 'local_1',
          title: 'First',
          artist: 'Artist',
          thumbnailUrl: '',
          localFilePath: f1.path,
        ),
        Song(
          videoId: 'local_2',
          title: 'Last',
          artist: 'Artist',
          thumbnailUrl: '',
          localFilePath: f2.path,
        ),
      ];

      await player.playSongs(songs, startIndex: 1);
      expect(player.index, 1);
      expect(player.isPlayingLocal, isTrue);

      await player.next();
      expect(player.index, 0);
      expect(player.current?.videoId, 'local_1');
    });
  });

  group('UpdateController semver comparison', () {
    test('isNewerVersion compares semantic versions accurately', () {
      expect(UpdateController.isNewerVersion('0.3.0', '0.2.0'), isTrue);
      expect(UpdateController.isNewerVersion('v0.2.1', '0.2.0'), isTrue);
      expect(UpdateController.isNewerVersion('1.0.0', '0.9.9'), isTrue);
      expect(UpdateController.isNewerVersion('0.2.0', '0.2.0'), isFalse);
      expect(UpdateController.isNewerVersion('0.1.9', '0.2.0'), isFalse);
    });
  });

  group('EqualizerController', () {
    test('applies clean Bass Boost preset, resets bass on other presets, and persists', () async {
      SharedPreferences.setMockInitialValues({});
      final eq = EqualizerController();
      await eq.init();

      await eq.applyPreset('Bass Boost');
      expect(eq.enabled, isTrue);
      expect(eq.preset, 'Bass Boost');
      expect(eq.bassBoost, 300);
      expect(eq.bands[0].levelMb, 450);
      expect(eq.bands[1].levelMb, lessThanOrEqualTo(150));

      final reloaded = EqualizerController();
      await reloaded.init();
      expect(reloaded.enabled, isTrue);
      expect(reloaded.preset, 'Bass Boost');
      expect(reloaded.bassBoost, 300);
      expect(reloaded.bands[0].levelMb, 450);

      await reloaded.applyPreset('Pop');
      expect(reloaded.bassBoost, 0);
    });
  });

  group('Artwork URLs & Pure Black UX', () {
    test('upgradeArtworkUrl upgrades googleusercontent, ggpht, and ytimg URLs with fallbacks', () {
      expect(
        upgradeArtworkUrl('https://lh3.googleusercontent.com/abc=w60-h60-l90-rj'),
        'https://lh3.googleusercontent.com/abc=w1200-h1200-l90-rj',
      );
      expect(
        upgradeArtworkUrl('https://yt3.ggpht.com/xyz=s120-c-k-c0x00ffffff-no-rj'),
        'https://yt3.ggpht.com/xyz=w1200-h1200-l90-rj',
      );

      const ytSong = Song(
        videoId: 'qU9mHegkTc4',
        title: '505',
        artist: 'Arctic Monkeys',
        thumbnailUrl: 'https://i.ytimg.com/vi/qU9mHegkTc4/hqdefault.jpg',
      );
      expect(
        ytSong.highResThumb,
        'https://i.ytimg.com/vi/qU9mHegkTc4/maxresdefault.jpg',
      );
      expect(
        ytSong.artworkFallbackUrls,
        [
          'https://i.ytimg.com/vi/qU9mHegkTc4/maxresdefault.jpg',
          'https://i.ytimg.com/vi/qU9mHegkTc4/sddefault.jpg',
          'https://i.ytimg.com/vi/qU9mHegkTc4/hqdefault.jpg',
        ],
      );
    });

    test('setPureBlack(true) switches ThemeMode.light to ThemeMode.dark', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController();
      await settings.load();
      await settings.setThemeMode(ThemeMode.light);
      expect(settings.themeMode, ThemeMode.light);

      await settings.setPureBlack(true);
      expect(settings.pureBlack, isTrue);
      expect(settings.themeMode, ThemeMode.dark);
    });

    test('restoreWrappedOnHome clears dismissed year', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController();
      await settings.load();
      await settings.dismissWrappedForYear(2026);
      expect(settings.wrappedDismissedYear, 2026);

      await settings.restoreWrappedOnHome();
      expect(settings.wrappedDismissedYear, isNull);
    });

    test('persists playerSliderStyle and keeps weatherTheme exclusive with artworkDynamicColor', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController();
      await settings.load();
      expect(settings.playerSliderStyle, PlayerSliderStyle.standard);

      await settings.setPlayerSliderStyle(PlayerSliderStyle.squiggly);
      await settings.setWeatherTheme(true);
      expect(settings.weatherTheme, isTrue);
      expect(settings.artworkDynamicColor, isFalse);

      final reloaded = SettingsController();
      await reloaded.load();
      expect(reloaded.playerSliderStyle, PlayerSliderStyle.squiggly);
      expect(reloaded.weatherTheme, isTrue);

      await reloaded.setArtworkDynamicColor(true);
      expect(reloaded.artworkDynamicColor, isTrue);
      expect(reloaded.weatherTheme, isFalse);
    });

    test('WeatherThemeController.mapWmoCode maps weather conditions to labels and colors', () {
      expect(WeatherThemeController.mapWmoCode(0, isDay: true).label, 'Sunny');
      expect(WeatherThemeController.mapWmoCode(0, isDay: false).label, 'Clear night');
      expect(WeatherThemeController.mapWmoCode(63, isDay: true).label, 'Rainy');
      expect(WeatherThemeController.mapWmoCode(73, isDay: true).label, 'Snowy');
      expect(WeatherThemeController.mapWmoCode(95, isDay: true).label, 'Thunderstorm');

      final now = DateTime.now();
      expect(
        WeatherThemeInfo(
          code: 63,
          isDay: true,
          label: 'Rainy',
          seedColor: const Color(0xFF1E88E5),
          updatedAt: now,
        ).isRaining,
        isTrue,
      );
      expect(
        WeatherThemeInfo(
          code: 0,
          isDay: true,
          label: 'Sunny',
          seedColor: const Color(0xFFF59E0B),
          updatedAt: now,
        ).isRaining,
        isFalse,
      );
    });

    test('WeatherThemeController.resolveEffectiveWmoCode suppresses false zero-precip rain and classifies ambience', () {
      // Zero precipitation drizzle falls back to cloud cover / clear
      expect(
        WeatherThemeController.resolveEffectiveWmoCode(
          rawCode: 51,
          precipitationMm: 0.0,
          cloudCover: 85,
        ),
        3,
      );
      expect(
        WeatherThemeController.resolveEffectiveWmoCode(
          rawCode: 80,
          precipitationMm: 0.0,
          cloudCover: 45,
        ),
        2,
      );
      expect(
        WeatherThemeController.resolveEffectiveWmoCode(
          rawCode: 61,
          precipitationMm: 0.0,
          cloudCover: 10,
        ),
        0,
      );
      // Actual rain is kept; heavy precipitation upgrades to 65
      expect(
        WeatherThemeController.resolveEffectiveWmoCode(
          rawCode: 61,
          precipitationMm: 0.9,
          cloudCover: 90,
        ),
        61,
      );
      expect(
        WeatherThemeController.resolveEffectiveWmoCode(
          rawCode: 95,
          precipitationMm: 0.5,
          cloudCover: 67,
        ),
        2,
      );
      expect(
        WeatherThemeController.resolveEffectiveWmoCode(
          rawCode: 61,
          precipitationMm: 4.2,
          cloudCover: 100,
        ),
        65,
      );

      // Ground-station METAR mapping (e.g. Kelapa Gading -> WIHH SCT dry)
      expect(
        WeatherThemeController.mapMetarToWmoCode(wxString: null, cover: 'SCT'),
        2,
      );
      expect(
        WeatherThemeController.mapMetarToWmoCode(wxString: '', cover: 'CLR'),
        0,
      );
      expect(
        WeatherThemeController.mapMetarToWmoCode(wxString: null, cover: 'OVC'),
        3,
      );
      expect(
        WeatherThemeController.mapMetarToWmoCode(wxString: '-RA', cover: 'BKN'),
        53,
      );
      expect(
        WeatherThemeController.mapMetarToWmoCode(wxString: '+RA', cover: 'OVC'),
        65,
      );
      expect(
        WeatherThemeController.mapMetarToWmoCode(wxString: 'TSRA', cover: 'OVC'),
        95,
      );

      final refNow = DateTime.utc(2026, 12, 20, 6, 30);
      final picked = WeatherThemeController.pickNearestFreshMetar(
        [
          {
            'icaoId': 'WIII',
            'lat': -6.125,
            'lon': 106.659,
            'obsTime': refNow.millisecondsSinceEpoch ~/ 1000 - 1800,
            'cover': 'SCT',
          },
          {
            'icaoId': 'WIHH',
            'lat': -6.267,
            'lon': 106.891,
            'obsTime': refNow.millisecondsSinceEpoch ~/ 1000 - 1800,
            'cover': 'SCT',
          },
          {
            'icaoId': 'STALE',
            'lat': -6.158,
            'lon': 106.905,
            'obsTime': refNow.millisecondsSinceEpoch ~/ 1000 - 20000,
            'cover': 'OVC',
          },
        ],
        -6.158,
        106.905,
        now: refNow,
      );
      expect(picked?['icaoId'], 'WIHH');
      expect(
        WeatherThemeController.estimateIsDay(-6.158, 106.905, refNow),
        isTrue,
      );
      expect(
        WeatherThemeController.estimateIsDay(
          -6.158,
          106.905,
          DateTime.utc(2026, 12, 20, 16, 0),
        ),
        isFalse,
      );

      final now = DateTime.now();
      WeatherAmbience ambienceFor(int code, {bool isDay = true}) =>
          WeatherThemeInfo(
            code: code,
            isDay: isDay,
            label: '',
            seedColor: const Color(0xFF000000),
            updatedAt: now,
          ).ambience;

      expect(ambienceFor(0, isDay: true), WeatherAmbience.sunny);
      expect(ambienceFor(0, isDay: false), WeatherAmbience.clearNight);
      expect(ambienceFor(3), WeatherAmbience.cloudy);
      expect(ambienceFor(53), WeatherAmbience.lightRain);
      expect(ambienceFor(65), WeatherAmbience.heavyRain);
      expect(ambienceFor(95), WeatherAmbience.thunderstorm);
      expect(ambienceFor(73), WeatherAmbience.snowy);
    });

    test('HistoryPage.sortEvents orders by newest or oldest timestamp', () {
      const s1 = Song(
        videoId: 'v1',
        title: 'First',
        artist: 'Artist',
        thumbnailUrl: '',
      );
      const s2 = Song(
        videoId: 'v2',
        title: 'Second',
        artist: 'Artist',
        thumbnailUrl: '',
      );
      const s3 = Song(
        videoId: 'v3',
        title: 'Third',
        artist: 'Artist',
        thumbnailUrl: '',
      );
      final events = [
        PlayEvent(
          song: s2,
          timestamp: DateTime(2026, 6, 2, 12),
          listenedSeconds: 180,
        ),
        PlayEvent(
          song: s1,
          timestamp: DateTime(2026, 6, 1, 12),
          listenedSeconds: 180,
        ),
        PlayEvent(
          song: s3,
          timestamp: DateTime(2026, 6, 3, 12),
          listenedSeconds: 180,
        ),
      ];

      final newest = HistoryPage.sortEvents(events, newestFirst: true);
      expect(newest.map((e) => e.song.videoId).toList(), ['v3', 'v2', 'v1']);

      final oldest = HistoryPage.sortEvents(events, newestFirst: false);
      expect(oldest.map((e) => e.song.videoId).toList(), ['v1', 'v2', 'v3']);
    });

    test('shareCardCatalogCode returns deterministic 6-char uppercase hex', () {
      final a = shareCardCatalogCode('qU9mHegkTc4');
      final b = shareCardCatalogCode('qU9mHegkTc4');
      final c = shareCardCatalogCode('dQw4w9WgXcQ');
      expect(a, b);
      expect(a, isNot(c));
      expect(RegExp(r'^[0-9A-F]{6}$').hasMatch(a), isTrue);
      expect(RegExp(r'^[0-9A-F]{6}$').hasMatch(shareCardCatalogCode('')), isTrue);
    });

    test('YtmParser.parseTrackMeta extracts album, year, and duration from next JSON', () {
      final meta = YtmParser.parseTrackMeta('vid_endless', {
        'contents': {
          'playlistPanelVideoRenderer': {
            'videoId': 'vid_endless',
            'longBylineText': {
              'runs': [
                {'text': 'Diana Ross'},
                {'text': ' • '},
                {
                  'text': 'To Love Again (Expanded Edition)',
                  'navigationEndpoint': {
                    'browseEndpoint': {'browseId': 'MPREb_12345'},
                  },
                },
                {'text': ' • '},
                {'text': '2019'},
              ],
            },
            'lengthText': {
              'runs': [
                {'text': '4:26'},
              ],
            },
          },
        },
      });
      expect(meta, isNotNull);
      expect(meta!.album, 'To Love Again (Expanded Edition)');
      expect(meta.year, '2019');
      expect(meta.duration, const Duration(minutes: 4, seconds: 26));
    });

    test('CapturedAudioStream.formatBadge computes codec and bitrate label', () {
      final opus = CapturedAudioStream(
        videoId: 'v1',
        cleanUrl:
            'https://rr1.googlevideo.com/videoplayback?itag=251&dur=266.0&mime=audio%2Fwebm',
        mimeType: 'audio/webm',
        contentLength: 4954250,
        capturedAt: DateTime.now(),
      );
      expect(opus.formatBadge(), 'OPUS • 149 KBPS');

      final aac = CapturedAudioStream(
        videoId: 'v2',
        cleanUrl:
            'https://rr1.googlevideo.com/videoplayback?itag=140&mime=audio%2Fmp4',
        mimeType: 'audio/mp4',
        contentLength: 0,
        capturedAt: DateTime.now(),
      );
      expect(aac.formatBadge(), 'AAC • 128 KBPS');
    });

    test('Data saver lowers artwork resolution and restores cleanly when disabled', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsController();
      await settings.load();
      addTearDown(() async => settings.setDataSaver(false));

      await settings.setDataSaver(true);
      expect(SettingsController.isDataSaverEnabled, isTrue);
      expect(
        upgradeArtworkUrl('https://lh3.googleusercontent.com/abc=w60-h60-l90-rj'),
        'https://lh3.googleusercontent.com/abc=w240-h240-l70-rj',
      );
      expect(
        upgradeArtworkUrl('https://i.ytimg.com/vi/qU9mHegkTc4/hqdefault.jpg'),
        'https://i.ytimg.com/vi/qU9mHegkTc4/mqdefault.jpg',
      );

      await settings.setDataSaver(false);
      expect(SettingsController.isDataSaverEnabled, isFalse);
      expect(
        upgradeArtworkUrl('https://i.ytimg.com/vi/qU9mHegkTc4/hqdefault.jpg'),
        'https://i.ytimg.com/vi/qU9mHegkTc4/maxresdefault.jpg',
      );
    });
  });

  group('Equalizer headroom, Storage & PlaylistImporter', () {
    test('effectiveBandLevels cuts 230Hz mud and normalizes peak at 100% bass boost', () async {
      SharedPreferences.setMockInitialValues({});
      final eq = EqualizerController();
      await eq.init();
      await eq.applyPreset('Bass Boost');
      await eq.setBassBoost(1000);

      final eff = eq.effectiveBandLevels();
      final peak = eff.reduce((a, b) => a > b ? a : b);
      expect(peak, lessThanOrEqualTo(500));
      expect(eff[1], lessThan(eff[0]));
      expect(eff[1], lessThan(eff[4]));
    });

    test('StorageManager.formatBytes formats sizes cleanly', () {
      expect(StorageManager.formatBytes(0), '0 B');
      expect(StorageManager.formatBytes(512), '512 B');
      expect(StorageManager.formatBytes(1536), '1.5 KB');
      expect(StorageManager.formatBytes(135 * 1024 * 1024), '135 MB');
    });

    test('PlaylistImporter extracts IDs and parses Spotify & Apple Music HTML', () {
      expect(
        PlaylistImporter.extractYoutubePlaylistId(
          'https://music.youtube.com/playlist?list=PL1234567890abcd',
        ),
        'PL1234567890abcd',
      );
      expect(
        PlaylistImporter.extractSpotifyPlaylistId(
          'https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M?si=abc',
        ),
        '37i9dQZF1DXcBWIGoYBM5M',
      );

      const spotifyHtml =
          '<script id="__NEXT_DATA__" type="application/json">'
          '{"props":{"pageProps":{"state":{"data":{"entity":{"name":"Road Trip",'
          '"trackList":[{"title":"505","subtitle":"Arctic Monkeys"},'
          '{"title":"Earrings","subtitle":"Malcolm Todd"}]}}}}}}</script>';
      final sp = PlaylistImporter.parseSpotifyEmbedHtml(spotifyHtml);
      expect(sp.name, 'Road Trip');
      expect(sp.tracks.length, 2);
      expect(sp.tracks.first.title, '505');
      expect(sp.tracks.first.artist, 'Arctic Monkeys');

      const appleHtml =
          '<script type="application/ld+json">'
          '{"name":"Late Night","track":[{"name":"Midnight City","byArtist":{"name":"M83"}}]}'
          '</script>';
      final ap = PlaylistImporter.parseAppleMusicHtml(appleHtml);
      expect(ap.name, 'Late Night');
      expect(ap.tracks.length, 1);
      expect(ap.tracks.first.title, 'Midnight City');
      expect(ap.tracks.first.artist, 'M83');
    });
  });
}

class _FakeChartsTransport implements InnerTubeTransport {
  @override
  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    final browseId = body['browseId'] as String? ?? '';
    if (browseId == 'FEmusic_charts') {
      return {
        'contents': {
          'singleColumnBrowseResultsRenderer': {
            'tabs': [
              {
                'tabRenderer': {
                  'content': {
                    'sectionListRenderer': {
                      'contents': [
                        {
                          'musicCarouselShelfRenderer': {
                            'header': {
                              'musicCarouselShelfBasicHeaderRenderer': {
                                'title': {
                                  'runs': [
                                    {'text': 'Video charts'},
                                  ],
                                },
                              },
                            },
                            'contents': [
                              {
                                'musicTwoRowItemRenderer': {
                                  'title': {
                                    'runs': [
                                      {'text': 'Trending 20 United Kingdom'},
                                    ],
                                  },
                                  'navigationEndpoint': {
                                    'browseEndpoint': {
                                      'browseId': 'VL_UK_TRENDING',
                                    },
                                  },
                                },
                              },
                            ],
                          },
                        },
                      ],
                    },
                  },
                },
              },
            ],
          },
        },
      };
    }
    if (browseId == 'VL_UK_TRENDING') {
      return {
        'contents': {
          'twoColumnBrowseResultsRenderer': {
            'secondaryContents': {
              'sectionListRenderer': {
                'contents': [
                  {
                    'musicPlaylistShelfRenderer': {
                      'contents': [
                        {
                          'musicResponsiveListItemRenderer': {
                            'playlistItemData': {'videoId': 'uk_vid_1'},
                            'flexColumns': [
                              {
                                'musicResponsiveListItemFlexColumnRenderer': {
                                  'text': {
                                    'runs': [
                                      {'text': 'UK Hit Track'},
                                    ],
                                  },
                                },
                              },
                              {
                                'musicResponsiveListItemFlexColumnRenderer': {
                                  'text': {
                                    'runs': [
                                      {'text': 'European Artist'},
                                    ],
                                  },
                                },
                              },
                            ],
                          },
                        },
                      ],
                    },
                  },
                ],
              },
            },
          },
        },
      };
    }
    if (browseId == 'FEmusic_explore') {
      return {
        'contents': {
          'singleColumnBrowseResultsRenderer': {
            'tabs': [
              {
                'tabRenderer': {
                  'content': {
                    'sectionListRenderer': {
                      'contents': [
                        {
                          'musicCarouselShelfRenderer': {
                            'header': {
                              'musicCarouselShelfBasicHeaderRenderer': {
                                'title': {
                                  'runs': [
                                    {'text': 'Trending'},
                                  ],
                                },
                              },
                            },
                            'contents': [
                              {
                                'musicResponsiveListItemRenderer': {
                                  'playlistItemData': {'videoId': 'local_vid'},
                                  'flexColumns': [
                                    {
                                      'musicResponsiveListItemFlexColumnRenderer': {
                                        'text': {
                                          'runs': [
                                            {'text': 'Local Track'},
                                          ],
                                        },
                                      },
                                    },
                                    {
                                      'musicResponsiveListItemFlexColumnRenderer': {
                                        'text': {
                                          'runs': [
                                            {'text': 'Local Artist'},
                                          ],
                                        },
                                      },
                                    },
                                  ],
                                },
                              },
                            ],
                          },
                        },
                      ],
                    },
                  },
                },
              },
            ],
          },
        },
      };
    }
    return {};
  }
}
