import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/download/download_manager.dart';
import '../../core/engine/youtube_engine.dart';
import '../../core/innertube/music_repository.dart';
import '../../core/library/liked_songs_controller.dart';
import '../../core/models/music_models.dart';
import '../../core/player/player_controller.dart';
import '../collection/collection_page.dart';
import '../settings/settings_page.dart';
import '../widgets/octave_logo.dart';
import '../widgets/song_tile.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.onViewDownloads,
    this.onOpenLikedSongs,
  });

  final VoidCallback? onViewDownloads;
  final VoidCallback? onOpenLikedSongs;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  HomeFeed? _feed;
  String? _selectedMoodParams;
  bool _loading = true;
  bool _moodLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
        _moodLoading = false;
      });
    }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final engine = context.watch<YouTubeEngine>();
    final player = context.read<PlayerController>();

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            OctaveLogo(size: 28),
            SizedBox(width: 10),
            Text('Octave'),
          ],
        ),
        actions: [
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
      body: Column(
        children: [
          if (engine.error != null)
            MaterialBanner(
              content: Text(engine.error!),
              leading: Icon(Icons.cloud_off_rounded, color: theme.colorScheme.error),
              actions: [
                TextButton(
                  onPressed: () async {
                    await engine.reload();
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
            child: RefreshIndicator(
              onRefresh: () => _load(
                forceRefresh: true,
                moodParams: _selectedMoodParams,
              ),
              child: _buildBody(theme, player),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(ThemeData theme, PlayerController player) {
    if (_loading && _feed == null) {
      return _HomeSkeleton(theme: theme);
    }

    if (_error != null && (_feed == null || _feed!.sections.isEmpty)) {
      return ListView(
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

    final likedCount = context.watch<LikedSongsController>().songs.length;
    final downloadedCount =
        context.watch<DownloadManager>().completedTasks.length;
    final chips = _feed?.chips ?? const <HomeChip>[];
    final sections = _feed?.sections ?? const <HomeSection>[];

    return ListView(
      padding: const EdgeInsets.only(bottom: 108),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _greeting(),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _QuickAccessCard(
                      icon: Icons.favorite_rounded,
                      title: 'Liked Songs',
                      subtitle:
                          '$likedCount ${likedCount == 1 ? 'song' : 'songs'}',
                      containerColor: theme.colorScheme.primaryContainer,
                      iconColor: theme.colorScheme.onPrimaryContainer,
                      onTap: widget.onOpenLikedSongs,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickAccessCard(
                      icon: Icons.download_done_rounded,
                      title: 'Downloads',
                      subtitle:
                          '$downloadedCount ${downloadedCount == 1 ? 'song' : 'songs'}',
                      containerColor: theme.colorScheme.secondaryContainer,
                      iconColor: theme.colorScheme.onSecondaryContainer,
                      onTap: widget.onViewDownloads,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        if (chips.isNotEmpty)
          SizedBox(
            height: 46,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: chips.length + 1,
              separatorBuilder: (c, i) => const SizedBox(width: 8),
              itemBuilder: (c, i) {
                if (i == 0) {
                  return FilterChip(
                    label: const Text('All'),
                    selected: _selectedMoodParams == null,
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
                  onSelected: (_) {
                    _load(moodParams: selected ? null : chip.params);
                  },
                );
              },
            ),
          ),

        if (_moodLoading)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: LinearProgressIndicator(),
          ),

        if (sections.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 80),
            child: Center(
              child: Text('No recommendations yet. Pull to refresh.'),
            ),
          )
        else
          for (final section in sections)
            _buildSection(context, theme, player, section),
      ],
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
      final colWidth = (MediaQuery.sizeOf(context).width * 0.86).clamp(280.0, 420.0);
      final maxRows = columns.isEmpty ? 1 : columns.first.length;

      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      section.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => player.playSongs(songs, startIndex: 0),
                    child: const Text('Play all'),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: maxRows * 76.0,
              child: ListView.separated(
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              section.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(
            height: 244,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: section.items.length,
              separatorBuilder: (c, i) => const SizedBox(width: 14),
              itemBuilder: (c, i) {
                final item = section.items[i];
                if (item is Song) {
                  return _SquareCard(
                    title: item.title,
                    subtitle: item.artist,
                    imageUrl: item.highResThumb,
                    showPlayBadge: true,
                    onTap: () => player.playSong(item),
                  );
                }
                final col = item as MusicCollection;
                return _SquareCard(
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
}

class _QuickAccessCard extends StatelessWidget {
  const _QuickAccessCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.containerColor,
    required this.iconColor,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color containerColor;
  final Color iconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: containerColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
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
            ],
          ),
        ),
      ),
    );
  }
}

class _SquareCard extends StatelessWidget {
  const _SquareCard({
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.onTap,
    this.isCircle = false,
    this.showPlayBadge = false,
  });

  final String title;
  final String subtitle;
  final String imageUrl;
  final VoidCallback onTap;
  final bool isCircle;
  final bool showPlayBadge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 156,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(isCircle ? 78 : 16),
                  child: CachedNetworkImage(
                    imageUrl: imageUrl,
                    width: 156,
                    height: 156,
                    fit: BoxFit.cover,
                    placeholder: (c, u) => Container(
                      width: 156,
                      height: 156,
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: const Icon(Icons.music_note_rounded, size: 36),
                    ),
                    errorWidget: (c, u, e) => Container(
                      width: 156,
                      height: 156,
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: const Icon(Icons.music_note_rounded, size: 36),
                    ),
                  ),
                ),
                if (showPlayBadge)
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface.withValues(alpha: 0.88),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        size: 22,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                height: 1.2,
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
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
                width: 160,
                height: 26,
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 64,
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      height: 64,
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ],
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
              for (int i = 0; i < 4; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: fill,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 180,
                              height: 14,
                              decoration: BoxDecoration(
                                color: fill,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              width: 110,
                              height: 12,
                              decoration: BoxDecoration(
                                color: fill,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              SizedBox(
                height: 190,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: 4,
                  separatorBuilder: (c, i) => const SizedBox(width: 14),
                  itemBuilder: (c, i) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 156,
                        height: 156,
                        decoration: BoxDecoration(
                          color: fill,
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 120,
                        height: 14,
                        decoration: BoxDecoration(
                          color: fill,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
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
