import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/download/download_manager.dart';
import '../../core/library/liked_songs_controller.dart';
import '../../core/models/music_models.dart';
import '../../core/player/player_controller.dart';
import 'download_action.dart';

class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    this.onTap,
    this.onViewDownloads,
    this.showIndex,
    this.compact = false,
  });

  final Song song;
  final VoidCallback? onTap;
  final VoidCallback? onViewDownloads;
  final int? showIndex;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final player = context.watch<PlayerController>();
    final downloads = context.watch<DownloadManager>();
    final likedSongs = context.watch<LikedSongsController>();
    final isCurrent = player.current?.videoId == song.videoId;
    final task = downloads.taskFor(song.videoId);
    final isLiked = likedSongs.isLiked(song.videoId);

    final subtitleParts = <String>[song.artist];
    if (song.durationLabel.isNotEmpty) {
      subtitleParts.add(song.durationLabel);
    }

    final thumbSize = compact ? 48.0 : 52.0;

    return ListTile(
      dense: compact,
      visualDensity: compact ? const VisualDensity(vertical: -1) : null,
      contentPadding: compact
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 0)
          : null,
      selected: isCurrent,
      selectedTileColor: theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
      onTap: onTap ?? () => player.playSong(song),
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIndex != null)
            SizedBox(
              width: 24,
              child: Text(
                '${showIndex! + 1}',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: isCurrent
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: CachedNetworkImage(
              imageUrl: song.thumbnailUrl.isNotEmpty
                  ? song.thumbnailUrl
                  : song.highResThumb,
              width: thumbSize,
              height: thumbSize,
              fit: BoxFit.cover,
              placeholder: (ctx, url) => Container(
                width: thumbSize,
                height: thumbSize,
                color: theme.colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.music_note_rounded, size: 22),
              ),
              errorWidget: (ctx, url, err) => Container(
                width: thumbSize,
                height: thumbSize,
                color: theme.colorScheme.surfaceContainerHighest,
                child: const Icon(Icons.music_note_rounded, size: 22),
              ),
            ),
          ),
        ],
      ),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyLarge?.copyWith(
          fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w500,
          color: isCurrent ? theme.colorScheme.primary : null,
        ),
      ),
      subtitle: Text(
        subtitleParts.join(' • '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: isLiked ? 'Remove from Liked Songs' : 'Add to Liked Songs',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 34, height: 34),
            padding: EdgeInsets.zero,
            icon: Icon(
              isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              size: 20,
              color: isLiked
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            onPressed: () async {
              final nowLiked = await likedSongs.toggle(song);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    nowLiked
                        ? 'Added "${song.title}" to Liked Songs'
                        : 'Removed "${song.title}" from Liked Songs',
                  ),
                ),
              );
            },
          ),
          _DownloadIndicator(
            task: task,
            onDownload: () => triggerSongDownload(
              context,
              song,
              onViewDownloads: onViewDownloads,
            ),
          ),
          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 34, height: 34),
            icon: const Icon(Icons.more_vert_rounded, size: 20),
            onSelected: (value) async {
              switch (value) {
                case 'next':
                  player.playNext(song);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Playing "${song.title}" next')),
                  );
                case 'queue':
                  player.addToQueue(song);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Added "${song.title}" to queue')),
                  );
                case 'like':
                  final nowLiked = await likedSongs.toggle(song);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        nowLiked
                            ? 'Added "${song.title}" to Liked Songs'
                            : 'Removed "${song.title}" from Liked Songs',
                      ),
                    ),
                  );
                case 'download':
                  triggerSongDownload(
                    context,
                    song,
                    onViewDownloads: onViewDownloads,
                  );
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'next',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.queue_play_next_rounded),
                  title: Text('Play next'),
                ),
              ),
              const PopupMenuItem(
                value: 'queue',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.add_to_queue_rounded),
                  title: Text('Add to queue'),
                ),
              ),
              PopupMenuItem(
                value: 'like',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                  ),
                  title: Text(
                    isLiked ? 'Remove from Liked Songs' : 'Add to Liked Songs',
                  ),
                ),
              ),
              const PopupMenuItem(
                value: 'download',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.download_rounded),
                  title: Text('Download'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DownloadIndicator extends StatelessWidget {
  const _DownloadIndicator({required this.task, required this.onDownload});

  final DownloadTask? task;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (task == null) {
      return IconButton(
        tooltip: 'Download',
        icon: const Icon(Icons.download_outlined, size: 20),
        onPressed: onDownload,
      );
    }
    switch (task!.status) {
      case DownloadStatus.queued:
        return const SizedBox(
          width: 36,
          height: 36,
          child: Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      case DownloadStatus.downloading:
        return SizedBox(
          width: 36,
          height: 36,
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                value: task!.progress > 0 ? task!.progress : null,
                strokeWidth: 2.5,
              ),
            ),
          ),
        );
      case DownloadStatus.done:
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Icon(
            Icons.download_done_rounded,
            size: 20,
            color: theme.colorScheme.primary,
          ),
        );
      case DownloadStatus.failed:
      case DownloadStatus.canceled:
        return IconButton(
          tooltip: 'Retry download',
          icon: Icon(
            Icons.error_outline_rounded,
            size: 20,
            color: theme.colorScheme.error,
          ),
          onPressed: onDownload,
        );
    }
  }
}
