import 'package:flutter_test/flutter_test.dart';
import 'package:octave_mobile/core/innertube/music_repository.dart';
import 'package:octave_mobile/core/innertube/transport.dart';
import 'package:octave_mobile/core/lyrics/lyrics_service.dart';
import 'package:octave_mobile/core/models/music_models.dart';
import 'package:octave_mobile/core/search/search_history_controller.dart';
import 'package:octave_mobile/core/stats/listening_stats_controller.dart';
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
