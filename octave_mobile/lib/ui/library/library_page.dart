import 'dart:math';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/download/download_manager.dart';
import '../../core/download/storage_helper.dart';
import '../../core/library/liked_songs_controller.dart';
import '../../core/models/music_models.dart';
import '../../core/player/player_controller.dart';
import '../../core/settings/settings_controller.dart';
import '../widgets/download_action.dart';
import '../widgets/song_tile.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.tabNotifier,
  });

  final ValueNotifier<int> tabNotifier;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.tabNotifier.value.clamp(0, 1),
    );
    widget.tabNotifier.addListener(_onExternalTabChange);
  }

  void _onExternalTabChange() {
    final target = widget.tabNotifier.value.clamp(0, 1);
    if (_tabController.index != target) {
      _tabController.animateTo(target);
    }
  }

  @override
  void dispose() {
    widget.tabNotifier.removeListener(_onExternalTabChange);
    _tabController.dispose();
    super.dispose();
  }

  void _switchToDownloaded() {
    widget.tabNotifier.value = 1;
    _tabController.animateTo(1);
  }

  @override
  Widget build(BuildContext context) {
    final likedCount = context.watch<LikedSongsController>().songs.length;
    final downloadedCount =
        context.watch<DownloadManager>().completedTasks.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(
              icon: const Icon(Icons.favorite_rounded),
              text: likedCount > 0 ? 'Liked Songs ($likedCount)' : 'Liked Songs',
            ),
            Tab(
              icon: const Icon(Icons.download_done_rounded),
              text: downloadedCount > 0
                  ? 'Downloaded ($downloadedCount)'
                  : 'Downloaded',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _LikedSongsTab(onViewDownloads: _switchToDownloaded),
          const _DownloadedTab(),
        ],
      ),
    );
  }
}

class _LikedSongsTab extends StatelessWidget {
  const _LikedSongsTab({required this.onViewDownloads});

  final VoidCallback onViewDownloads;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final liked = context.watch<LikedSongsController>().songs;
    final player = context.read<PlayerController>();

    if (liked.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.favorite_border_rounded,
                size: 60,
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 14),
              Text(
                'No liked songs yet',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Tap the heart icon on any song to save it here.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Icon(
                        Icons.favorite_rounded,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Liked Songs',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${liked.length} ${liked.length == 1 ? 'song' : 'songs'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => player.playSongs(liked, startIndex: 0),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Play all'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        final shuffled = List<Song>.from(liked)
                          ..shuffle(Random());
                        player.playSongs(shuffled, startIndex: 0);
                      },
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('Shuffle'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => triggerBatchDownload(
                        context,
                        liked,
                        onViewDownloads: onViewDownloads,
                      ),
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Download all'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (int i = 0; i < liked.length; i++)
          SongTile(
            song: liked[i],
            onViewDownloads: onViewDownloads,
            onTap: () => player.playSongs(liked, startIndex: i),
          ),
      ],
    );
  }
}

class _DownloadedTab extends StatelessWidget {
  const _DownloadedTab();

  Future<void> _changeFolder(BuildContext context) async {
    final settings = context.read<SettingsController>();
    final picked = await StorageHelper.pickDir();
    if (picked == null || picked.isEmpty) return;
    if (!context.mounted) return;
    try {
      await StorageHelper.ensureWritable(picked, context: context);
      await settings.setDownloadDir(picked);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Download folder updated to $picked')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final downloads = context.watch<DownloadManager>();
    final settings = context.watch<SettingsController>();
    final player = context.watch<PlayerController>();
    final active = downloads.activeTasks;
    final completed = downloads.completedTasks;
    final offlineSongs = completed
        .map((t) => t.song.copyWith(localFilePath: t.filePath))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: theme.colorScheme.secondaryContainer,
                  child: Icon(
                    Icons.folder_outlined,
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Download folder',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        settings.downloadDir ?? 'Default (Music/Octave)',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () => _changeFolder(context),
                  child: const Text('Change'),
                ),
              ],
            ),
          ),
        ),
        if (active.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'Active',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          for (final task in active)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: CachedNetworkImage(
                            imageUrl: task.song.thumbnailUrl.isNotEmpty
                                ? task.song.thumbnailUrl
                                : task.song.highResThumb,
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                            errorWidget: (c, u, e) => Container(
                              width: 44,
                              height: 44,
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.music_note_rounded, size: 18),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                task.song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                task.status == DownloadStatus.failed
                                    ? (task.error ?? 'Download failed')
                                    : task.status == DownloadStatus.queued
                                        ? 'Queued…'
                                        : (task.statusText ??
                                            (task.progress > 0
                                                ? 'Downloading ${(task.progress * 100).round()}%'
                                                : 'Preparing…')),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: task.status == DownloadStatus.failed
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (task.status == DownloadStatus.failed)
                          IconButton(
                            tooltip: 'Retry',
                            icon: const Icon(Icons.refresh_rounded),
                            onPressed: () => downloads.retry(task),
                          ),
                        IconButton(
                          tooltip: 'Cancel',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => downloads.cancel(task),
                        ),
                      ],
                    ),
                    if (task.status == DownloadStatus.downloading ||
                        task.status == DownloadStatus.queued) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: task.status == DownloadStatus.downloading &&
                                  task.progress > 0
                              ? task.progress
                              : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'Downloaded (${completed.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (offlineSongs.isNotEmpty) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => player.playSongs(offlineSongs, startIndex: 0),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('Play all'),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  final shuffled = List<Song>.from(offlineSongs)
                    ..shuffle(Random());
                  player.playSongs(shuffled, startIndex: 0);
                },
                icon: const Icon(Icons.shuffle_rounded, size: 18),
                label: const Text('Shuffle'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        if (completed.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Column(
              children: [
                Icon(
                  Icons.download_for_offline_outlined,
                  size: 56,
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                ),
                const SizedBox(height: 12),
                Text(
                  'No downloaded songs yet',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tap the download icon on any track to save it offline.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          )
        else
          for (int i = 0; i < completed.length; i++)
            Builder(
              builder: (ctx) {
                final task = completed[i];
                final offlineSong = offlineSongs[i];
                final isCurrent =
                    player.current?.videoId == task.song.videoId;
                return ListTile(
                  selected: isCurrent,
                  selectedTileColor: theme.colorScheme.secondaryContainer
                      .withValues(alpha: 0.45),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  onTap: () => player.playSongs(offlineSongs, startIndex: i),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: CachedNetworkImage(
                      imageUrl: task.song.thumbnailUrl.isNotEmpty
                          ? task.song.thumbnailUrl
                          : task.song.highResThumb,
                      width: 50,
                      height: 50,
                      fit: BoxFit.cover,
                      errorWidget: (c, u, e) => Container(
                        width: 50,
                        height: 50,
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.music_note_rounded, size: 22),
                      ),
                    ),
                  ),
                  title: Text(
                    task.song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight:
                          isCurrent ? FontWeight.w600 : FontWeight.w500,
                      color: isCurrent ? theme.colorScheme.primary : null,
                    ),
                  ),
                  subtitle: Text(
                    task.song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) {
                      switch (v) {
                        case 'next':
                          player.playNext(offlineSong);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Playing "${task.song.title}" next'),
                            ),
                          );
                        case 'queue':
                          player.addToQueue(offlineSong);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content:
                                  Text('Added "${task.song.title}" to queue'),
                            ),
                          );
                        case 'location':
                          showDialog<void>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('File location'),
                              content: SelectableText(
                                task.filePath ?? task.targetDir,
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(),
                                  child: const Text('Close'),
                                ),
                              ],
                            ),
                          );
                        case 'delete':
                          downloads.deleteDownloaded(task);
                      }
                    },
                    itemBuilder: (ctx) => const [
                      PopupMenuItem(
                        value: 'next',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.queue_play_next_rounded),
                          title: Text('Play next'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'queue',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.add_to_queue_rounded),
                          title: Text('Add to queue'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'location',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.folder_open_rounded),
                          title: Text('Show location'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.delete_outline_rounded),
                          title: Text('Delete file'),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
      ],
    );
  }
}
