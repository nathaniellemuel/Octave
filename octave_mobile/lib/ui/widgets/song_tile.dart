import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/download/download_manager.dart';
import '../../core/library/liked_songs_controller.dart';
import '../../core/models/music_models.dart';
import '../../core/player/player_controller.dart';
import 'download_action.dart';
import 'playlist_sheets.dart';

class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    this.onTap,
    this.onViewDownloads,
    this.showIndex,
    this.compact = false,
    this.minimalTrailing = false,
    this.showLikeButton = true,
    this.playlistId,
  });

  final Song song;
  final VoidCallback? onTap;
  final VoidCallback? onViewDownloads;
  final int? showIndex;
  final bool compact;
  final bool minimalTrailing;
  final bool showLikeButton;
  final String? playlistId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCurrent = context.select<PlayerController, bool>(
      (p) => p.current?.videoId == song.videoId,
    );
    final task = context.select<DownloadManager, DownloadTask?>(
      (d) => d.taskFor(song.videoId),
    );
    final isLiked = showLikeButton && !minimalTrailing
        ? context.select<LikedSongsController, bool>(
            (l) => l.isLiked(song.videoId),
          )
        : false;

    final subtitleParts = <String>[song.artist];
    if (song.durationLabel.isNotEmpty) {
      subtitleParts.add(song.durationLabel);
    }

    final thumbSize = compact ? 48.0 : 52.0;
    final memWidth =
        (thumbSize * MediaQuery.devicePixelRatioOf(context)).round();

    return RepaintBoundary(
      child: ListTile(
        dense: compact,
        visualDensity: compact ? const VisualDensity(vertical: -1) : null,
        contentPadding: compact
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 0)
            : null,
        selected: isCurrent,
        selectedTileColor:
            theme.colorScheme.secondaryContainer.withValues(alpha: 0.45),
        onTap: onTap ?? () => context.read<PlayerController>().playSong(song),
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
                memCacheWidth: memWidth,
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
        trailing: minimalTrailing
            ? IconButton(
                tooltip: 'More options',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.more_vert_rounded, size: 20),
                onPressed: () => showSongOptionsSheet(
                  context,
                  song,
                  onViewDownloads: onViewDownloads,
                  playlistId: playlistId,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showLikeButton)
                    IconButton(
                      tooltip: isLiked
                          ? 'Remove from Liked Songs'
                          : 'Add to Liked Songs',
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints.tightFor(width: 34, height: 34),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        isLiked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 20,
                        color: isLiked
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      onPressed: () async {
                        final nowLiked =
                            await context.read<LikedSongsController>().toggle(song);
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
                  IconButton(
                    tooltip: 'More options',
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints.tightFor(width: 34, height: 34),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.more_vert_rounded, size: 20),
                    onPressed: () => showSongOptionsSheet(
                      context,
                      song,
                      onViewDownloads: onViewDownloads,
                      playlistId: playlistId,
                    ),
                  ),
                ],
              ),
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
