import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'core/download/download_manager.dart';
import 'core/engine/youtube_engine.dart';
import 'core/innertube/music_repository.dart';
import 'core/innertube/transport.dart';
import 'core/library/liked_songs_controller.dart';
import 'core/library/playlists_controller.dart';
import 'core/player/audio_handler.dart';
import 'core/player/equalizer_controller.dart';
import 'core/player/home_widget_bridge.dart';
import 'core/player/player_controller.dart';
import 'core/search/search_history_controller.dart';
import 'core/settings/settings_controller.dart';
import 'core/stats/listening_stats_controller.dart';
import 'core/theme/artwork_color_controller.dart';
import 'core/theme/weather_theme_controller.dart';
import 'core/update/update_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = SettingsController();
  await settings.load();

  final stats = ListeningStatsController();
  await stats.load();

  final engine = YouTubeEngine();
  final transport = WebViewTransport(engine);
  final repository = MusicRepository(transport);
  final player = PlayerController(engine, repository, stats: stats);
  final downloads = DownloadManager(settings, engine: engine);
  await downloads.loadCompleted();
  final likedSongs = LikedSongsController();
  await likedSongs.load();
  final playlists = PlaylistsController();
  await playlists.load();
  final searchHistory = SearchHistoryController();
  await searchHistory.load();
  final artworkColor = ArtworkColorController(player);
  HomeWidgetBridge(player, artworkColor);
  final weatherTheme = WeatherThemeController();
  await weatherTheme.load();
  if (settings.weatherTheme) {
    unawaited(weatherTheme.refreshIfStale());
  }
  final updater = UpdateController();
  await updater.init();
  final equalizer = EqualizerController();
  await equalizer.init();

  await AudioService.init(
    builder: () => OctaveAudioHandler(player),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.octave.music.audio',
      androidNotificationChannelName: 'Octave playback',
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: false,
    ),
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: stats),
        ChangeNotifierProvider.value(value: engine),
        Provider.value(value: repository),
        ChangeNotifierProvider.value(value: player),
        ChangeNotifierProvider.value(value: downloads),
        ChangeNotifierProvider.value(value: likedSongs),
        ChangeNotifierProvider.value(value: playlists),
        ChangeNotifierProvider.value(value: searchHistory),
        ChangeNotifierProvider.value(value: artworkColor),
        ChangeNotifierProvider.value(value: weatherTheme),
        ChangeNotifierProvider.value(value: updater),
        ChangeNotifierProvider.value(value: equalizer),
      ],
      child: const OctaveApp(),
    ),
  );
}
