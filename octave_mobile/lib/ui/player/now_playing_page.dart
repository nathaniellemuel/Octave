import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../../core/download/download_manager.dart';
import '../../core/innertube/music_repository.dart';
import '../../core/library/liked_songs_controller.dart';
import '../../core/lyrics/lyrics_service.dart';
import '../../core/models/music_models.dart';
import '../../core/player/player_controller.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/weather_theme_controller.dart';
import '../share/share_studio_page.dart';
import '../widgets/download_action.dart';
import '../widgets/player_seek_bar.dart';
import '../widgets/playlist_sheets.dart';
import '../widgets/song_artwork.dart';
import '../widgets/weather_ambience_overlay.dart';
import 'queue_sheet.dart';

class NowPlayingPage extends StatefulWidget {
  const NowPlayingPage({super.key, this.onViewDownloads});

  final VoidCallback? onViewDownloads;

  @override
  State<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends State<NowPlayingPage>
    with SingleTickerProviderStateMixin {
  double? _dragValue;
  bool _showLyrics = false;
  String? _lyricsVideoId;
  bool _lyricsLoading = false;
  LyricsResult? _lyricsResult;
  List<GlobalKey> _lyricLineKeys = const [];
  DateTime? _manualScrollUntil;
  int _lastScrolledLine = -1;
  final ScrollController _lyricsScrollController = ScrollController();

  double _dragOffsetY = 0;
  late final AnimationController _dismissResetCtrl;
  Animation<double>? _dismissResetAnim;

  @override
  void initState() {
    super.initState();
    _dismissResetCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        final anim = _dismissResetAnim;
        if (anim != null && mounted) {
          setState(() => _dragOffsetY = anim.value);
        }
      });
  }

  @override
  void dispose() {
    _dismissResetCtrl.dispose();
    _lyricsScrollController.dispose();
    super.dispose();
  }

  void _onDismissDragUpdate(DragUpdateDetails details) {
    if (_showLyrics) return;
    _dismissResetCtrl.stop();
    final next = (_dragOffsetY + details.delta.dy).clamp(0.0, 500.0);
    if (next != _dragOffsetY) {
      setState(() => _dragOffsetY = next);
    }
  }

  void _onDismissDragEnd(DragEndDetails details) {
    if (_showLyrics) return;
    final velocity = details.primaryVelocity ?? 0;
    if (_dragOffsetY > 120 || velocity > 450) {
      Navigator.of(context).pop();
      return;
    }
    _dismissResetAnim = Tween<double>(begin: _dragOffsetY, end: 0).animate(
      CurvedAnimation(parent: _dismissResetCtrl, curve: Curves.easeOutCubic),
    );
    _dismissResetCtrl
      ..reset()
      ..forward();
  }

  Future<void> _ensureLyrics(Song song) async {
    if (_lyricsVideoId == song.videoId && (_lyricsLoading || _lyricsResult != null)) {
      return;
    }
    setState(() {
      _lyricsVideoId = song.videoId;
      _lyricsLoading = true;
      _lyricsResult = null;
      _lyricLineKeys = const [];
      _lastScrolledLine = -1;
    });
    final repo = context.read<MusicRepository>();
    final playerDur = context.read<PlayerController>().duration.inSeconds;
    final res = await LyricsService.fetchLyrics(
      song,
      repo,
      durationOverrideSeconds: playerDur > 0 ? playerDur : null,
    );
    if (!mounted || _lyricsVideoId != song.videoId) return;
    setState(() {
      _lyricsResult = res;
      _lyricLineKeys = List.generate(
        res?.lines.length ?? 0,
        (_) => GlobalKey(),
      );
      _lyricsLoading = false;
    });
  }

  void _syncScroll(int activeIndex) {
    if (activeIndex < 0 ||
        activeIndex >= _lyricLineKeys.length ||
        activeIndex == _lastScrolledLine) {
      return;
    }
    _lastScrolledLine = activeIndex;
    if (_manualScrollUntil != null &&
        DateTime.now().isBefore(_manualScrollUntil!)) {
      return;
    }
    final lineContext = _lyricLineKeys[activeIndex].currentContext;
    if (lineContext == null) return;
    Scrollable.ensureVisible(
      lineContext,
      alignment: 0.35,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  String _format(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 86400);
    final mins = totalSec ~/ 60;
    final secs = (totalSec % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final player = context.watch<PlayerController>();
    final downloads = context.watch<DownloadManager>();
    final likedSongs = context.watch<LikedSongsController>();
    final weatherAmbience = context.select<SettingsController, bool>(
          (s) => s.weatherTheme,
        )
        ? context.select<WeatherThemeController, WeatherAmbience>(
            (w) => w.info?.ambience ?? WeatherAmbience.none,
          )
        : WeatherAmbience.none;
    final song = player.current;

    if (song == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Nothing playing')),
      );
    }

    if (_showLyrics && _lyricsVideoId != song.videoId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureLyrics(song);
      });
    }

    final durationMs = player.duration.inMilliseconds.toDouble();
    final positionMs = (_dragValue ?? player.position.inMilliseconds.toDouble())
        .clamp(0.0, durationMs > 0 ? durationMs : 1.0);
    final task = downloads.taskFor(song.videoId);

    final compactActionStyle = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
      minimumSize: const Size(0, 42),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

    final dragFraction = (_dragOffsetY / 360.0).clamp(0.0, 1.0);
    return Transform.translate(
      offset: Offset(0, _dragOffsetY),
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(dragFraction * 24),
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          color: Color.alphaBlend(
            theme.colorScheme.primaryContainer.withValues(alpha: 0.28),
            theme.colorScheme.surface,
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: WeatherAmbienceOverlay(ambience: weatherAmbience),
              ),
              Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              flexibleSpace: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragUpdate: _onDismissDragUpdate,
                onVerticalDragEnd: _onDismissDragEnd,
              ),
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
          onPressed: () => Navigator.of(context).pop(),
        ),
        centerTitle: true,
        title: Column(
          children: [
            Text(
              song.isLocal ? 'PLAYING FROM DOWNLOADS' : 'PLAYING FROM OCTAVE',
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 1.1,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (song.album != null && song.album!.isNotEmpty)
              Text(
                song.album!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.share_rounded),
            onPressed: () => showShareStudio(
              context,
              song: song,
              allLyrics: _lyricsResult?.lines,
            ),
          ),
          IconButton(
            tooltip: 'Queue',
            icon: const Icon(Icons.queue_music_rounded),
            onPressed: () => _openQueue(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.96, end: 1.0).animate(anim),
                      child: child,
                    ),
                  ),
                  child: _showLyrics
                      ? _buildLyricsPanel(theme, player)
                      : GestureDetector(
                          key: ValueKey('art-${song.videoId}'),
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragUpdate: _onDismissDragUpdate,
                          onVerticalDragEnd: _onDismissDragEnd,
                          child: Center(
                            child: AspectRatio(
                              aspectRatio: 1,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 340),
                                child: Hero(
                                  tag: 'artwork-${song.videoId}',
                                  child: Material(
                                    elevation: 6,
                                    borderRadius: BorderRadius.circular(24),
                                    clipBehavior: Clip.antiAlias,
                                    child: SongArtwork.fromSong(
                                      song,
                                      placeholderIconSize: 72,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),
              if (player.ad)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Chip(
                    avatar: const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    label: const Text('Skipping ad…'),
                    backgroundColor: theme.colorScheme.secondaryContainer,
                  ),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Builder(
                    builder: (ctx) {
                      final liked = likedSongs.isLiked(song.videoId);
                      return IconButton(
                        tooltip: liked
                            ? 'Remove from Liked Songs'
                            : 'Add to Liked Songs',
                        iconSize: 28,
                        icon: Icon(
                          liked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: liked
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        onPressed: () async {
                          final nowLiked = await likedSongs.toggle(song);
                          if (!ctx.mounted) return;
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(
                                nowLiked
                                    ? 'Added to Liked Songs'
                                    : 'Removed from Liked Songs',
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Builder(
                builder: (ctx) {
                  final sliderStyle =
                      ctx.select<SettingsController, PlayerSliderStyle>(
                    (s) => s.playerSliderStyle,
                  );
                  final fraction = durationMs > 0
                      ? (positionMs / durationMs).clamp(0.0, 1.0)
                      : 0.0;
                  final buffered = song.isLocal
                      ? 1.0
                      : (fraction + 0.14).clamp(0.0, 1.0);
                  return PlayerSeekBar(
                    value: fraction,
                    bufferedValue: buffered,
                    style: sliderStyle,
                    isPlaying: player.playing && !player.buffering,
                    enabled: durationMs > 0,
                    onChanged: durationMs > 0
                        ? (f) => setState(() => _dragValue = f * durationMs)
                        : null,
                    onChangeEnd: durationMs > 0
                        ? (f) {
                            setState(() => _dragValue = null);
                            player.seek(
                              Duration(milliseconds: (f * durationMs).round()),
                            );
                          }
                        : null,
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _format(Duration(milliseconds: positionMs.round())),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      _format(player.duration),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Shuffle',
                    icon: Icon(
                      Icons.shuffle_rounded,
                      color: player.shuffle
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    onPressed: player.toggleShuffle,
                  ),
                  IconButton(
                    tooltip: 'Previous',
                    iconSize: 34,
                    icon: const Icon(Icons.skip_previous_rounded),
                    onPressed: player.previous,
                  ),
                  SizedBox(
                    width: 72,
                    height: 72,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: player.togglePlay,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) => ScaleTransition(
                          scale: anim,
                          child: FadeTransition(opacity: anim, child: child),
                        ),
                        child: player.buffering
                            ? SizedBox(
                                key: const ValueKey('buffering'),
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  color: theme.colorScheme.onPrimary,
                                ),
                              )
                            : Icon(
                                player.playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                key: ValueKey(player.playing ? 'pause' : 'play'),
                                size: 38,
                              ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next',
                    iconSize: 34,
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: player.next,
                  ),
                  IconButton(
                    tooltip: 'Repeat',
                    icon: Icon(
                      player.repeatMode == PlayerRepeatMode.one
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded,
                      color: player.repeatMode != PlayerRepeatMode.off
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    onPressed: player.cycleRepeatMode,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: song.isLocal
                        ? FilledButton.tonalIcon(
                            style: compactActionStyle,
                            onPressed: null,
                            icon: const Icon(Icons.offline_pin_rounded, size: 18),
                            label: const Text(
                              'Offline',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              softWrap: false,
                            ),
                          )
                        : _DownloadButton(
                            task: task,
                            style: compactActionStyle,
                            onPressed: () => triggerSongDownload(
                              context,
                              song,
                              onViewDownloads: () {
                                Navigator.of(context).pop();
                                widget.onViewDownloads?.call();
                              },
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 42,
                    height: 42,
                    child: IconButton.filledTonal(
                      padding: EdgeInsets.zero,
                      tooltip: _showLyrics ? 'Hide lyrics' : 'Lyrics',
                      icon: Icon(
                        Icons.lyrics_rounded,
                        size: 20,
                        color: _showLyrics ? theme.colorScheme.primary : null,
                      ),
                      onPressed: () {
                        setState(() => _showLyrics = !_showLyrics);
                        if (_showLyrics) _ensureLyrics(song);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 42,
                    height: 42,
                    child: IconButton.filledTonal(
                      padding: EdgeInsets.zero,
                      tooltip: 'Add to playlist',
                      icon: const Icon(Icons.playlist_add_rounded, size: 20),
                      onPressed: () => showAddToPlaylistSheet(context, [song]),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      style: compactActionStyle,
                      onPressed: () => _openQueue(context),
                      icon: const Icon(Icons.queue_music_rounded, size: 18),
                      label: Text(
                        'Queue (${player.queue.length})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
      ),
            ],
          ),
    ),
    ),
    );
  }

  Widget _buildLyricsPanel(ThemeData theme, PlayerController player) {
    final cs = theme.colorScheme;
    if (_lyricsLoading) {
      return const Center(
        key: ValueKey('lyrics-loading'),
        child: CircularProgressIndicator(),
      );
    }
    final res = _lyricsResult;
    if (res == null || res.lines.isEmpty) {
      return Center(
        key: const ValueKey('lyrics-empty'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lyrics_outlined,
              size: 48,
              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 10),
            Text(
              'No lyrics available',
              style: theme.textTheme.titleMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    final activeIdx = res.activeIndexAt(player.position);
    if (res.isSynced && activeIdx >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncScroll(activeIdx);
      });
    }

    return Container(
      key: ValueKey('lyrics-${_lyricsVideoId ?? ''}'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  res.isSynced ? 'Synced lyrics' : 'Lyrics',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      res.source,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Share lyrics',
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints.tightFor(width: 32, height: 32),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.share_rounded, size: 18),
                      onPressed: () => _openShareLyrics(
                        player.current!,
                        res.lines,
                        activeIdx >= 0 ? activeIdx : 0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: NotificationListener<UserScrollNotification>(
              onNotification: (notification) {
                if (notification.direction != ScrollDirection.idle) {
                  _manualScrollUntil =
                      DateTime.now().add(const Duration(seconds: 3));
                }
                return false;
              },
              child: SingleChildScrollView(
                controller: _lyricsScrollController,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < res.lines.length; i++)
                      Builder(
                        builder: (ctx) {
                          final line = res.lines[i];
                          final isActive = res.isSynced && i == activeIdx;
                          return InkWell(
                            key: i < _lyricLineKeys.length
                                ? _lyricLineKeys[i]
                                : null,
                            borderRadius: BorderRadius.circular(10),
                            onTap: line.timestamp != null
                                ? () {
                                    _manualScrollUntil = null;
                                    player.seek(line.timestamp!);
                                  }
                                : null,
                            onLongPress: () => _openShareLyrics(
                              player.current!,
                              res.lines,
                              i,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 4,
                              ),
                              child: AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 220),
                                style: (isActive
                                        ? theme.textTheme.titleLarge
                                        : theme.textTheme.titleMedium)!
                                    .copyWith(
                                  fontWeight: isActive
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: !res.isSynced || isActive
                                      ? cs.onSurface
                                      : cs.onSurfaceVariant
                                          .withValues(alpha: 0.55),
                                  height: 1.35,
                                ),
                                child: Text(line.text),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openShareLyrics(
    Song song,
    List<LyricLine> lines,
    int initialIndex,
  ) async {
    final picked = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute<List<String>>(
        builder: (_) => SelectLyricsPage(
          song: song,
          lines: lines,
          initialIndex: initialIndex,
        ),
      ),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    await showShareStudio(
      context,
      song: song,
      allLyrics: lines,
      initialSelectedLyrics: picked,
      initialMode: ShareCardMode.lyrics,
    );
  }

  void _openQueue(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const QueueSheet(),
    );
  }
}

class _DownloadButton extends StatelessWidget {
  const _DownloadButton({
    required this.task,
    required this.onPressed,
    required this.style,
  });

  final DownloadTask? task;
  final VoidCallback onPressed;
  final ButtonStyle style;

  @override
  Widget build(BuildContext context) {
    if (task == null) {
      return FilledButton.tonalIcon(
        style: style,
        onPressed: onPressed,
        icon: const Icon(Icons.download_rounded, size: 18),
        label: const Text(
          'Download',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
        ),
      );
    }
    switch (task!.status) {
      case DownloadStatus.queued:
      case DownloadStatus.downloading:
        final pct = (task!.progress * 100).round();
        return FilledButton.tonalIcon(
          style: style,
          onPressed: null,
          icon: SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              value: task!.progress > 0 ? task!.progress : null,
              strokeWidth: 2,
            ),
          ),
          label: Text(
            pct > 0 ? '$pct%' : 'Saving…',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
          ),
        );
      case DownloadStatus.done:
        return FilledButton.tonalIcon(
          style: style,
          onPressed: null,
          icon: const Icon(Icons.download_done_rounded, size: 18),
          label: const Text(
            'Saved',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
          ),
        );
      case DownloadStatus.failed:
      case DownloadStatus.canceled:
        return FilledButton.tonalIcon(
          style: style,
          onPressed: onPressed,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text(
            'Retry',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
          ),
        );
    }
  }
}
