import 'dart:async';
import 'dart:math';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/engine/youtube_engine.dart';
import '../../core/innertube/music_repository.dart';
import '../../core/library/liked_songs_controller.dart';
import '../../core/models/music_models.dart';
import '../../core/player/player_controller.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/stats/listening_stats_controller.dart';
import '../../core/theme/weather_theme_controller.dart';
import '../collection/collection_page.dart';
import '../history/history_page.dart';
import '../settings/settings_page.dart';
import '../widgets/christmas_snow_overlay.dart';
import '../widgets/expressive_refresh_indicator.dart';
import '../widgets/octave_logo.dart';
import '../widgets/song_tile.dart';
import '../widgets/weather_ambience_overlay.dart';
import '../wrapped/wrapped_home_card.dart';

String greetingForHour(int hour) {
  if (hour >= 5 && hour < 12) return 'Good morning';
  if (hour >= 12 && hour < 17) return 'Good afternoon';
  if (hour >= 17 && hour < 21) return 'Good evening';
  return 'Good night';
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.onViewDownloads,
  });

  final VoidCallback? onViewDownloads;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final PageController _speedDialController = PageController();
  HomeFeed? _feed;
  String? _selectedMoodParams;
  bool _loading = true;
  bool _moodLoading = false;
  String? _error;
  int _speedDialPage = 0;
  late String _greetingText;
  Timer? _clockTimer;
  List<Song> _recommended = const [];
  String? _recommendedSeedTitle;
  String? _recommendedSeedId;
  final ChristmasSnowController _snowController = ChristmasSnowController();
  double _logoScale = 1.0;

  static const _powerChannel = MethodChannel('octave/power');

  void _onLogoTapped() {
    unawaited(HapticFeedback.heavyImpact());
    unawaited(
      _powerChannel
          .invokeMethod<bool>('vibratePop')
          .catchError((_) => false),
    );
    _snowController.shoot(origin: const Offset(46, 54));
    setState(() => _logoScale = 1.18);
    Future<void>.delayed(const Duration(milliseconds: 170), () {
      if (mounted) {
        setState(() => _logoScale = 1.0);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _greetingText = greetingForHour(DateTime.now().hour);
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _refreshGreeting();
    });
    _load();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _speedDialController.dispose();
    _snowController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshGreeting();
    }
  }

  void _refreshGreeting() {
    final next = greetingForHour(DateTime.now().hour);
    if (next != _greetingText && mounted) {
      setState(() => _greetingText = next);
    }
  }

  Future<void> _load({bool forceRefresh = false, String? moodParams}) async {
    final switchingMood = moodParams != _selectedMoodParams;
    setState(() {
      if (switchingMood && _feed != null) {
        _moodLoading = true;
      } else {
        _loading = true;
      }
      _selectedMoodParams = moodParams;
      _error = null;
    });

    try {
      final feed = await context.read<MusicRepository>().homeFeed(
        moodParams: moodParams,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _feed = feed;
        _loading = false;
        _moodLoading = false;
      });
      if (moodParams == null) {
        unawaited(_loadRecommendations(force: forceRefresh));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
        _moodLoading = false;
      });
    }
  }

  Future<void> _loadRecommendations({bool force = false}) async {
    final stats = context.read<ListeningStatsController>();
    final top = stats.topSongs(StatsRange.month, limit: 3);
    final seed = top.isNotEmpty
        ? top.first.song
        : (stats.recentlyPlayed(limit: 1).isNotEmpty
            ? stats.recentlyPlayed(limit: 1).first
            : null);
    if (seed == null || seed.videoId.isEmpty) return;
    if (!force && _recommendedSeedId == seed.videoId && _recommended.isNotEmpty) {
      return;
    }

    try {
      final radio = await context.read<MusicRepository>().radio(seed.videoId);
      if (!mounted) return;
      final seen = <String>{seed.videoId};
      final filtered = <Song>[];
      for (final s in radio) {
        if (s.videoId.isNotEmpty && seen.add(s.videoId)) {
          filtered.add(s);
          if (filtered.length >= 12) break;
        }
      }
      if (filtered.isNotEmpty) {
        setState(() {
          _recommended = filtered;
          _recommendedSeedId = seed.videoId;
          _recommendedSeedTitle = seed.title;
        });
      }
    } catch (_) {}
  }

  void _openCollection(MusicCollection col) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CollectionPage(
          collection: col,
          onViewDownloads: widget.onViewDownloads,
        ),
      ),
    );
  }

  List<Song> _collectSpeedDialSongs(
    List<Song> recent,
    List<Song> liked,
    List<HomeSection> sections,
  ) {
    final seen = <String>{};
    final out = <Song>[];

    void addSong(Song s) {
      if (s.videoId.isNotEmpty && seen.add(s.videoId)) {
        out.add(s);
      }
    }

    for (final s in recent) {
      addSong(s);
      if (out.length >= 24) return out;
    }
    for (final s in liked) {
      addSong(s);
      if (out.length >= 24) return out;
    }
    for (final sec in sections) {
      for (final item in sec.items) {
        if (item is Song) {
          addSong(item);
          if (out.length >= 24) return out;
        }
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final engineError = context.select<YouTubeEngine, String?>((e) => e.error);
    final weatherAmbience = context.select<SettingsController, bool>(
          (s) => s.weatherTheme,
        )
        ? context.select<WeatherThemeController, WeatherAmbience>(
            (w) => w.info?.ambience ?? WeatherAmbience.none,
          )
        : WeatherAmbience.none;
    final player = context.read<PlayerController>();

    return Stack(
      children: [
        Scaffold(
          appBar: AppBar(
            title: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _onLogoTapped,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedScale(
                      scale: _logoScale,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutBack,
                      child: const OctaveLogo(size: 28),
                    ),
                    const SizedBox(width: 10),
                    const Text('Octave'),
                  ],
                ),
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Listening history',
                icon: const Icon(Icons.history_rounded),
                onPressed: () {
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(
                      builder: (_) => HistoryPage(
                        onViewDownloads: widget.onViewDownloads,
                      ),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () {
                  Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsPage(),
                    ),
                  );
                },
              ),
            ],
          ),
          body: Stack(
            children: [
              Positioned.fill(
                child: WeatherAmbienceOverlay(ambience: weatherAmbience),
              ),
              Column(
                children: [
                  if (engineError != null)
                    MaterialBanner(
                      content: Text(engineError),
                      leading: Icon(
                        Icons.cloud_off_rounded,
                        color: theme.colorScheme.error,
                      ),
                      actions: [
                        TextButton(
                          onPressed: () async {
                            await context.read<YouTubeEngine>().reload();
                            await _load(
                              forceRefresh: true,
                              moodParams: _selectedMoodParams,
                            );
                          },
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  Expanded(
                    child: ExpressiveRefreshIndicator(
                      onRefresh: () => _load(
                        forceRefresh: true,
                        moodParams: _selectedMoodParams,
                      ),
                      child: Builder(
                        builder: (ctx) => _buildBody(ctx, theme, player),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Positioned.fill(
          child: ChristmasSnowOverlay(
            controller: _snowController,
          ),
        ),
      ],
    );
  }

  Widget _buildBody(
    BuildContext scrollContext,
    ThemeData theme,
    PlayerController player,
  ) {
    if (_loading && _feed == null) {
      return _HomeSkeleton(theme: theme);
    }

    if (_error != null && (_feed == null || _feed!.sections.isEmpty)) {
      return ListView(
        physics: ExpressiveRefreshIndicator.physicsOf(scrollContext),
        children: [
          const SizedBox(height: 100),
          Icon(
            Icons.wifi_off_rounded,
            size: 56,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Unable to load YouTube Music home.\n$_error',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton.tonalIcon(
              onPressed: () async {
                await context.read<YouTubeEngine>().reload();
                await _load(forceRefresh: true);
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ),
        ],
      );
    }

    final recent = context.watch<ListeningStatsController>().recentlyPlayed(limit: 12);
    final liked = context.watch<LikedSongsController>().songs;
    final chips = _feed?.chips ?? const <HomeChip>[];
    final sections = _feed?.sections ?? const <HomeSection>[];
    final speedDialSongs = _collectSpeedDialSongs(recent, liked, sections);

    final itemBuilders = <WidgetBuilder>[
      (ctx) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Text(
              _greetingText,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
          ),
      if (chips.isNotEmpty)
        (ctx) => SizedBox(
              height: 44,
              child: ListView.separated(
                addAutomaticKeepAlives: false,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: chips.length + 1,
                separatorBuilder: (c, i) => const SizedBox(width: 8),
                itemBuilder: (c, i) {
                  if (i == 0) {
                    return FilterChip(
                      label: const Text('All'),
                      selected: _selectedMoodParams == null,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) {
                        if (_selectedMoodParams != null) {
                          _load(moodParams: null);
                        }
                      },
                    );
                  }
                  final chip = chips[i - 1];
                  final selected = _selectedMoodParams == chip.params;
                  return FilterChip(
                    label: Text(chip.title),
                    selected: selected,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      _load(moodParams: selected ? null : chip.params);
                    },
                  );
                },
              ),
            ),
      if (_moodLoading)
        (ctx) => const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: LinearProgressIndicator(),
            ),
      (ctx) => const WrappedHomeCard(),
      if (speedDialSongs.isNotEmpty && _selectedMoodParams == null)
        (ctx) => RepaintBoundary(
              child: _buildSpeedDial(ctx, theme, player, speedDialSongs),
            ),
      if (recent.isNotEmpty && _selectedMoodParams == null)
        (ctx) => RepaintBoundary(
              child: _buildRecentlyPlayed(theme, player, recent),
            ),
      if (_recommended.isNotEmpty && _selectedMoodParams == null)
        (ctx) => RepaintBoundary(
              child: _buildSection(
                ctx,
                theme,
                player,
                HomeSection(
                  title: _recommendedSeedTitle != null
                      ? 'Similar to $_recommendedSeedTitle'
                      : 'Recommended for you',
                  items: _recommended,
                ),
              ),
            ),
      if (sections.isEmpty)
        (ctx) => const Padding(
              padding: EdgeInsets.symmetric(vertical: 80),
              child: Center(
                child: Text('No recommendations yet. Pull to refresh.'),
              ),
            )
      else
        for (final section in sections)
          (ctx) => RepaintBoundary(
                child: _buildSection(ctx, theme, player, section),
              ),
      if (chips.isNotEmpty)
        (ctx) => RepaintBoundary(child: _buildMoodsGrid(theme, chips)),
    ];

    return CustomScrollView(
      scrollCacheExtent: const ScrollCacheExtent.pixels(900),
      physics: ExpressiveRefreshIndicator.physicsOf(scrollContext),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 112),
          sliver: SliverList.builder(
            addAutomaticKeepAlives: false,
            itemCount: itemBuilders.length,
            itemBuilder: (ctx, i) => itemBuilders[i](ctx),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(
    ThemeData theme,
    String title, {
    VoidCallback? onAction,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (onAction != null)
            SizedBox(
              width: 34,
              height: 34,
              child: IconButton.filledTonal(
                padding: EdgeInsets.zero,
                iconSize: 20,
                onPressed: onAction,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSpeedDial(
    BuildContext context,
    ThemeData theme,
    PlayerController player,
    List<Song> songs,
  ) {
    final pages = <List<Song>>[];
    for (int i = 0; i < songs.length; i += 8) {
      pages.add(songs.sublist(i, (i + 8).clamp(0, songs.length)));
    }
    final screenW = MediaQuery.sizeOf(context).width;
    final tileSize = ((screenW - 32 - 16) / 3).clamp(80.0, 140.0);
    final gridHeight = tileSize * 3 + 16;

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            theme,
            'Speed dial',
            onAction: () => player.playSongs(songs, startIndex: 0),
          ),
          SizedBox(
            height: gridHeight,
            child: PageView.builder(
              controller: _speedDialController,
              itemCount: pages.length,
              onPageChanged: (idx) => setState(() => _speedDialPage = idx),
              itemBuilder: (ctx, pageIdx) {
                final slice = pages[pageIdx];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemCount: 9,
                    itemBuilder: (c, i) {
                      if (i == 8) {
                        return _DiceShuffleTile(
                          onTap: () {
                            final shuffled = List<Song>.from(songs)
                              ..shuffle(Random());
                            player.playSongs(shuffled, startIndex: 0);
                          },
                        );
                      }
                      if (i >= slice.length) {
                        return Container(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                          ),
                        );
                      }
                      final song = slice[i];
                      return _SpeedDialTile(
                        song: song,
                        onTap: () => player.playSong(song),
                      );
                    },
                  ),
                );
              },
            ),
          ),
          if (pages.length > 1) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < pages.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == _speedDialPage ? 14 : 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i == _speedDialPage
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentlyPlayed(
    ThemeData theme,
    PlayerController player,
    List<Song> recent,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            theme,
            'Keep listening',
            onAction: () => player.playSongs(recent, startIndex: 0),
          ),
          SizedBox(
            height: 196,
            child: ListView.separated(
              addAutomaticKeepAlives: false,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: recent.length,
              separatorBuilder: (c, i) => const SizedBox(width: 12),
              itemBuilder: (c, i) {
                final song = recent[i];
                return _SquareCard(
                  width: 136,
                  title: song.title,
                  subtitle: song.artist,
                  imageUrl: song.highResThumb,
                  onTap: () => player.playSong(song),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(
    BuildContext context,
    ThemeData theme,
    PlayerController player,
    HomeSection section,
  ) {
    if (section.isSongList) {
      final songs = section.items.whereType<Song>().toList();
      final columns = <List<Song>>[];
      for (int i = 0; i < songs.length; i += 4) {
        columns.add(songs.sublist(i, (i + 4).clamp(0, songs.length)));
      }
      final colWidth =
          (MediaQuery.sizeOf(context).width * 0.86).clamp(280.0, 420.0);
      final maxRows = columns.isEmpty ? 1 : columns.first.length;

      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              theme,
              section.title,
              onAction: songs.isEmpty
                  ? null
                  : () => player.playSongs(songs, startIndex: 0),
            ),
            SizedBox(
              height: maxRows * 74.0,
              child: ListView.separated(
                addAutomaticKeepAlives: false,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                scrollDirection: Axis.horizontal,
                itemCount: columns.length,
                separatorBuilder: (c, i) => const SizedBox(width: 4),
                itemBuilder: (c, colIdx) {
                  final colSongs = columns[colIdx];
                  return SizedBox(
                    width: colWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final song in colSongs)
                          SongTile(
                            song: song,
                            compact: true,
                            minimalTrailing: true,
                            onViewDownloads: widget.onViewDownloads,
                            onTap: () => player.playSong(song),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            theme,
            section.title,
            onAction: section.items.isNotEmpty
                ? () {
                    final first = section.items.first;
                    if (first is Song) {
                      player.playSong(first);
                    } else if (first is MusicCollection) {
                      _openCollection(first);
                    }
                  }
                : null,
          ),
          SizedBox(
            height: 196,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: section.items.length,
              separatorBuilder: (c, i) => const SizedBox(width: 12),
              itemBuilder: (c, i) {
                final item = section.items[i];
                if (item is Song) {
                  return _SquareCard(
                    width: 136,
                    title: item.title,
                    subtitle: item.artist,
                    imageUrl: item.highResThumb,
                    onTap: () => player.playSong(item),
                  );
                }
                final col = item as MusicCollection;
                return _SquareCard(
                  width: 136,
                  title: col.title,
                  subtitle: col.subtitle,
                  imageUrl: col.highResThumb,
                  isCircle: col.type == CollectionType.artist,
                  onTap: () => _openCollection(col),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMoodsGrid(ThemeData theme, List<HomeChip> chips) {
    final cs = theme.colorScheme;
    final items = chips.take(8).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Moods & genres',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 48,
            ),
            itemCount: items.length,
            itemBuilder: (ctx, i) {
              final chip = items[i];
              final selected = _selectedMoodParams == chip.params;
              return Material(
                color: selected
                    ? cs.primaryContainer
                    : cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _load(moodParams: selected ? null : chip.params),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: double.infinity,
                        color: selected
                            ? cs.primary
                            : cs.primary.withValues(alpha: 0.45),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          chip.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? cs.onPrimaryContainer
                                : cs.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SpeedDialTile extends StatelessWidget {
  const _SpeedDialTile({
    required this.song,
    required this.onTap,
  });

  final Song song;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      color: theme.colorScheme.surfaceContainerHighest,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CachedNetworkImage(
              imageUrl: song.highResThumb.isNotEmpty
                  ? song.highResThumb
                  : song.thumbnailUrl,
              memCacheWidth: (140 * MediaQuery.devicePixelRatioOf(context)).round(),
              fit: BoxFit.cover,
              errorWidget: (c, u, e) => const Icon(Icons.music_note_rounded),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.78),
                  ],
                  stops: const [0.45, 1.0],
                ),
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 7,
              child: Text(
                song.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiceShuffleTile extends StatefulWidget {
  const _DiceShuffleTile({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_DiceShuffleTile> createState() => _DiceShuffleTileState();
}

class _DiceShuffleTileState extends State<_DiceShuffleTile>
    with SingleTickerProviderStateMixin {
  static const _powerChannel = MethodChannel('octave/power');
  late final AnimationController _controller;
  List<int> _rollSequence = const [5];
  int _currentFace = 5;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    HapticFeedback.selectionClick();
    unawaited(
      _powerChannel
          .invokeMethod<bool>('vibrateTick')
          .catchError((_) => false),
    );
    final rng = Random();
    int target = rng.nextInt(6) + 1;
    if (target == _currentFace) {
      target = (target % 6) + 1;
    }
    final seq = <int>[
      rng.nextInt(6) + 1,
      rng.nextInt(6) + 1,
      rng.nextInt(6) + 1,
      target,
    ];
    setState(() {
      _rollSequence = seq;
      _currentFace = target;
    });
    _controller.forward(from: 0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      color: cs.secondaryContainer,
      child: InkWell(
        onTap: _handleTap,
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (ctx, _) {
              final v = _controller.value;
              final isRolling = _controller.isAnimating;
              final idx = isRolling
                  ? (v * _rollSequence.length)
                      .floor()
                      .clamp(0, _rollSequence.length - 1)
                  : _rollSequence.length - 1;
              final face = isRolling ? _rollSequence[idx] : _currentFace;
              final curved = Curves.easeOutBack.transform(v);
              final angle = isRolling ? curved * pi : 0.0;
              final scale = isRolling
                  ? 1.0 + 0.16 * sin(v * pi)
                  : 1.0;

              return Transform.rotate(
                angle: angle,
                child: Transform.scale(
                  scale: scale,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: CustomPaint(
                      painter: _DiceFacePainter(
                        face: face,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DiceFacePainter extends CustomPainter {
  const _DiceFacePainter({
    required this.face,
    required this.color,
  });

  final int face;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..color = color.withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(12),
      ),
      outline,
    );

    final pipPaint = Paint()..color = color;
    final r = size.width * 0.095;
    final left = size.width * 0.26;
    final mid = size.width * 0.50;
    final right = size.width * 0.74;
    final top = size.height * 0.26;
    final bottom = size.height * 0.74;

    final points = switch (face) {
      1 => [Offset(mid, mid)],
      2 => [Offset(left, top), Offset(right, bottom)],
      3 => [Offset(left, top), Offset(mid, mid), Offset(right, bottom)],
      4 => [
        Offset(left, top),
        Offset(right, top),
        Offset(left, bottom),
        Offset(right, bottom),
      ],
      5 => [
        Offset(left, top),
        Offset(right, top),
        Offset(mid, mid),
        Offset(left, bottom),
        Offset(right, bottom),
      ],
      _ => [
        Offset(left, top),
        Offset(right, top),
        Offset(left, mid),
        Offset(right, mid),
        Offset(left, bottom),
        Offset(right, bottom),
      ],
    };

    for (final pt in points) {
      canvas.drawCircle(pt, r, pipPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _DiceFacePainter oldDelegate) =>
      oldDelegate.face != face || oldDelegate.color != color;
}

class _SquareCard extends StatelessWidget {
  const _SquareCard({
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.onTap,
    this.width = 136,
    this.isCircle = false,
  });

  final String title;
  final String subtitle;
  final String imageUrl;
  final VoidCallback onTap;
  final double width;
  final bool isCircle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(isCircle ? width / 2 : 12),
              child: CachedNetworkImage(
                imageUrl: imageUrl,
                width: width,
                height: width,
                memCacheWidth:
                    (width * MediaQuery.devicePixelRatioOf(context)).round(),
                fit: BoxFit.cover,
                placeholder: (c, u) => Container(
                  width: width,
                  height: width,
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.music_note_rounded, size: 34),
                ),
                errorWidget: (c, u, e) => Container(
                  width: width,
                  height: width,
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.music_note_rounded, size: 34),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (subtitle.isNotEmpty)
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HomeSkeleton extends StatefulWidget {
  const _HomeSkeleton({required this.theme});

  final ThemeData theme;

  @override
  State<_HomeSkeleton> createState() => _HomeSkeletonState();
}

class _HomeSkeletonState extends State<_HomeSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fill = widget.theme.colorScheme.surfaceContainerHighest;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final opacity = 0.45 + (_controller.value * 0.45);
        return Opacity(
          opacity: opacity,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                height: 82,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                width: 140,
                height: 22,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: 9,
                itemBuilder: (c, i) => Container(
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
