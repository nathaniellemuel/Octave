import 'package:flutter_test/flutter_test.dart';
import 'package:octave_mobile/core/library/playlists_controller.dart';
import 'package:octave_mobile/core/models/music_models.dart';
import 'package:octave_mobile/core/stats/listening_stats_controller.dart';
import 'package:octave_mobile/ui/home/home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const songA = Song(
    videoId: 'vid_a',
    title: 'Yellow',
    artist: 'Coldplay',
    thumbnailUrl: 'https://i.ytimg.com/vi/vid_a/hqdefault.jpg',
  );
  const songB = Song(
    videoId: 'vid_b',
    title: 'Fix You',
    artist: 'Coldplay',
    thumbnailUrl: 'https://i.ytimg.com/vi/vid_b/hqdefault.jpg',
  );
  const songC = Song(
    videoId: 'vid_c',
    title: 'Nights',
    artist: 'Frank Ocean',
    thumbnailUrl: 'https://i.ytimg.com/vi/vid_c/hqdefault.jpg',
  );

  group('greetingForHour', () {
    test('returns accurate time-of-day greetings', () {
      expect(greetingForHour(6), 'Good morning');
      expect(greetingForHour(11), 'Good morning');
      expect(greetingForHour(12), 'Good afternoon');
      expect(greetingForHour(16), 'Good afternoon');
      expect(greetingForHour(17), 'Good evening');
      expect(greetingForHour(20), 'Good evening');
      expect(greetingForHour(21), 'Good night');
      expect(greetingForHour(2), 'Good night');
    });
  });

  group('PlaylistsController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('creates, renames, toggles, reorders, and persists playlists', () async {
      final ctrl = PlaylistsController();
      await ctrl.load();

      final pl = await ctrl.createPlaylist('Chill Vibes', initialSongs: [songA]);
      expect(ctrl.playlists.length, 1);
      expect(ctrl.containsSong(pl.id, songA.videoId), isTrue);

      await ctrl.addSongs(pl.id, [songA, songB, songC]);
      expect(ctrl.byId(pl.id)!.songs.length, 3);

      await ctrl.renamePlaylist(pl.id, 'Late Night');
      expect(ctrl.byId(pl.id)!.name, 'Late Night');

      await ctrl.reorderSongs(pl.id, 0, 3);
      expect(ctrl.byId(pl.id)!.songs.last.videoId, songA.videoId);

      final reloaded = PlaylistsController();
      await reloaded.load();
      expect(reloaded.playlists.length, 1);
      expect(reloaded.playlists.first.name, 'Late Night');
      expect(reloaded.playlists.first.songs.length, 3);

      await reloaded.removeSong(pl.id, songB.videoId);
      expect(reloaded.byId(pl.id)!.songs.length, 2);

      await reloaded.deletePlaylist(pl.id);
      expect(reloaded.playlists, isEmpty);
    });
  });

  group('ListeningStatsController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('ranks songs and artists and filters by date range', () async {
      final stats = ListeningStatsController();
      await stats.load();

      final now = DateTime(2026, 12, 16, 20, 0);
      await stats.recordPlay(songA, listenedSeconds: 200, timestamp: now);
      await stats.recordPlay(
        songA,
        listenedSeconds: 180,
        timestamp: now.subtract(const Duration(days: 2)),
      );
      await stats.recordPlay(
        songC,
        listenedSeconds: 240,
        timestamp: now.subtract(const Duration(days: 45)),
      );

      expect(stats.totalPlays(StatsRange.week, now: now), 2);
      expect(stats.totalPlays(StatsRange.year, now: now), 3);
      expect(stats.totalSeconds(StatsRange.year, now: now), 620);

      final topSongs = stats.topSongs(StatsRange.year, now: now);
      expect(topSongs.first.song.videoId, songA.videoId);
      expect(topSongs.first.playCount, 2);

      final topArtists = stats.topArtists(StatsRange.year, now: now);
      expect(topArtists.first.artist, 'Coldplay');
      expect(topArtists.first.playCount, 2);

      expect(stats.peakListeningHour(StatsRange.year, now: now), 20);

      final reloaded = ListeningStatsController();
      await reloaded.load();
      expect(reloaded.totalPlays(StatsRange.allTime), 3);
    });
  });
}
