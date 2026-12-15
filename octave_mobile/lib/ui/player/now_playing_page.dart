import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/download/download_manager.dart';
import '../../core/library/liked_songs_controller.dart';
import '../../core/player/player_controller.dart';
import '../widgets/download_action.dart';
import 'queue_sheet.dart';

class NowPlayingPage extends StatefulWidget {
  const NowPlayingPage({super.key, this.onViewDownloads});

  final VoidCallback? onViewDownloads;

  @override
  State<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends State<NowPlayingPage> {
  double? _dragValue;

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
    final song = player.current;

    if (song == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Nothing playing')),
      );
    }

    final durationMs = player.duration.inMilliseconds.toDouble();
    final positionMs = (_dragValue ?? player.position.inMilliseconds.toDouble())
        .clamp(0.0, durationMs > 0 ? durationMs : 1.0);
    final task = downloads.taskFor(song.videoId);

    return Scaffold(
      backgroundColor: Color.alphaBlend(
        theme.colorScheme.primaryContainer.withValues(alpha: 0.28),
        theme.colorScheme.surface,
      ),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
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
            tooltip: 'Queue',
            icon: const Icon(Icons.queue_music_rounded),
            onPressed: () => _openQueue(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              const Spacer(),
              AspectRatio(
                aspectRatio: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: Hero(
                    tag: 'artwork-${song.videoId}',
                    child: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(24),
                      clipBehavior: Clip.antiAlias,
                      child: CachedNetworkImage(
                        imageUrl: song.highResThumb,
                        fit: BoxFit.cover,
                        placeholder: (ctx, url) => Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Icon(Icons.music_note_rounded, size: 72),
                        ),
                        errorWidget: (ctx, url, err) => Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Icon(Icons.music_note_rounded, size: 72),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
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
              const SizedBox(height: 18),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                ),
                child: Slider(
                  value: durationMs > 0 ? positionMs : 0,
                  max: durationMs > 0 ? durationMs : 1,
                  onChanged: durationMs > 0
                      ? (v) => setState(() => _dragValue = v)
                      : null,
                  onChangeEnd: durationMs > 0
                      ? (v) {
                          setState(() => _dragValue = null);
                          player.seek(Duration(milliseconds: v.round()));
                        }
                      : null,
                ),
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
              const SizedBox(height: 12),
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
                      child: player.buffering
                          ? SizedBox(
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
                              size: 38,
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
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  if (song.isLocal)
                    FilledButton.tonalIcon(
                      onPressed: null,
                      icon: const Icon(Icons.offline_pin_rounded),
                      label: const Text('Offline'),
                    )
                  else
                    _DownloadButton(
                      task: task,
                      onPressed: () => triggerSongDownload(
                        context,
                        song,
                        onViewDownloads: () {
                          Navigator.of(context).pop();
                          widget.onViewDownloads?.call();
                        },
                      ),
                    ),
                  FilledButton.tonalIcon(
                    onPressed: () => _openQueue(context),
                    icon: const Icon(Icons.queue_music_rounded),
                    label: Text('Queue (${player.queue.length})'),
                  ),
                ],
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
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
  const _DownloadButton({required this.task, required this.onPressed});

  final DownloadTask? task;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (task == null) {
      return FilledButton.tonalIcon(
        onPressed: onPressed,
        icon: const Icon(Icons.download_rounded),
        label: const Text('Download'),
      );
    }
    switch (task!.status) {
      case DownloadStatus.queued:
      case DownloadStatus.downloading:
        final pct = (task!.progress * 100).round();
        return FilledButton.tonalIcon(
          onPressed: null,
          icon: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              value: task!.progress > 0 ? task!.progress : null,
              strokeWidth: 2,
            ),
          ),
          label: Text(pct > 0 ? '$pct%' : 'Downloading…'),
        );
      case DownloadStatus.done:
        return FilledButton.tonalIcon(
          onPressed: null,
          icon: const Icon(Icons.download_done_rounded),
          label: const Text('Downloaded'),
        );
      case DownloadStatus.failed:
      case DownloadStatus.canceled:
        return FilledButton.tonalIcon(
          onPressed: onPressed,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Retry'),
        );
    }
  }
}
