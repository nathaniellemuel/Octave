import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/download/download_manager.dart';
import '../../core/library/liked_songs_controller.dart';
import '../../core/library/playlists_controller.dart';
import '../../core/models/music_models.dart';
import '../../core/player/player_controller.dart';
import '../share/share_studio_page.dart';
import 'download_action.dart';

class PlaylistCollageCover extends StatelessWidget {
  const PlaylistCollageCover({
    super.key,
    required this.songs,
    this.coverImagePath,
    this.size = 48,
    this.borderRadius = 10,
  });

  final List<Song> songs;
  final String? coverImagePath;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (coverImagePath != null && coverImagePath!.isNotEmpty) {
      final file = File(coverImagePath!);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
          ),
        );
      }
    }
    final urls = songs
        .map((s) => s.thumbnailUrl.isNotEmpty ? s.thumbnailUrl : s.highResThumb)
        .where((u) => u.isNotEmpty)
        .take(4)
        .toList();

    if (urls.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: Icon(
          Icons.queue_music_rounded,
          size: size * 0.48,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    if (urls.length < 4) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: CachedNetworkImage(
          imageUrl: urls.first,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorWidget: (c, u, e) => Container(
            width: size,
            height: size,
            color: theme.colorScheme.surfaceContainerHighest,
            child: Icon(Icons.queue_music_rounded, size: size * 0.45),
          ),
        ),
      );
    }

    final half = size / 2;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: Column(
          children: [
            Row(
              children: [
                _tile(urls[0], half, theme),
                _tile(urls[1], half, theme),
              ],
            ),
            Row(
              children: [
                _tile(urls[2], half, theme),
                _tile(urls[3], half, theme),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(String url, double dim, ThemeData theme) {
    return CachedNetworkImage(
      imageUrl: url,
      width: dim,
      height: dim,
      fit: BoxFit.cover,
      errorWidget: (c, u, e) => Container(
        width: dim,
        height: dim,
        color: theme.colorScheme.surfaceContainerHighest,
      ),
    );
  }
}

Future<UserPlaylist?> showCreatePlaylistDialog(
  BuildContext context, {
  List<Song> initialSongs = const [],
  String? suggestedName,
}) async {
  final controller = TextEditingController(text: suggestedName ?? '');
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('New playlist'),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'Playlist name',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (v) {
          if (v.trim().isNotEmpty) Navigator.of(ctx).pop(v.trim());
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final v = controller.text.trim();
            if (v.isNotEmpty) Navigator.of(ctx).pop(v);
          },
          child: const Text('Create'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (name == null || name.isEmpty || !context.mounted) return null;
  return context.read<PlaylistsController>().createPlaylist(
    name,
    initialSongs: initialSongs,
  );
}

Future<void> showRenamePlaylistDialog(
  BuildContext context,
  UserPlaylist playlist,
) async {
  final controller = TextEditingController(text: playlist.name);
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Rename playlist'),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'Playlist name',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (v) {
          if (v.trim().isNotEmpty) Navigator.of(ctx).pop(v.trim());
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final v = controller.text.trim();
            if (v.isNotEmpty) Navigator.of(ctx).pop(v);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (name == null || name.isEmpty || !context.mounted) return;
  await context.read<PlaylistsController>().renamePlaylist(playlist.id, name);
}

Future<void> showAddToPlaylistSheet(
  BuildContext context,
  List<Song> songs,
) async {
  if (songs.isEmpty) return;
  final singleSong = songs.length == 1 ? songs.first : null;

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useRootNavigator: true,
    builder: (ctx) {
      return Consumer<PlaylistsController>(
        builder: (ctx, playlistsCtrl, _) {
          final theme = Theme.of(ctx);
          final playlists = playlistsCtrl.playlists;

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Add to playlist',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      Icons.add_rounded,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  title: const Text('New playlist'),
                  onTap: () async {
                    final created = await showCreatePlaylistDialog(
                      ctx,
                      initialSongs: songs,
                    );
                    if (created != null && ctx.mounted) {
                      Navigator.of(ctx).pop();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              songs.length == 1
                                  ? 'Added "${songs.first.title}" to "${created.name}"'
                                  : 'Created "${created.name}" with ${created.songs.length} songs',
                            ),
                          ),
                        );
                      }
                    }
                  },
                ),
                if (playlists.isNotEmpty) const Divider(height: 1),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: playlists.length,
                    itemBuilder: (c, i) {
                      final pl = playlists[i];
                      final alreadyIn = singleSong != null &&
                          playlistsCtrl.containsSong(pl.id, singleSong.videoId);
                      return ListTile(
                        leading: PlaylistCollageCover(
                          songs: pl.songs,
                          coverImagePath: pl.coverImagePath,
                          size: 46,
                          borderRadius: 10,
                        ),
                        title: Text(
                          pl.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${pl.songs.length} ${pl.songs.length == 1 ? 'song' : 'songs'}',
                        ),
                        trailing: singleSong != null
                            ? Icon(
                                alreadyIn
                                    ? Icons.check_circle_rounded
                                    : Icons.add_circle_outline_rounded,
                                color: alreadyIn
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              )
                            : const Icon(Icons.add_rounded),
                        onTap: () async {
                          if (singleSong != null) {
                            final added = await playlistsCtrl
                                .toggleSongInPlaylist(pl.id, singleSong);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    added
                                        ? 'Added to "${pl.name}"'
                                        : 'Removed from "${pl.name}"',
                                  ),
                                ),
                              );
                            }
                          } else {
                            final count =
                                await playlistsCtrl.addSongs(pl.id, songs);
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    count > 0
                                        ? 'Added $count songs to "${pl.name}"'
                                        : 'Songs are already in "${pl.name}"',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );
    },
  );
}

Future<void> showSongOptionsSheet(
  BuildContext context,
  Song song, {
  VoidCallback? onViewDownloads,
  String? playlistId,
}) async {
  final player = context.read<PlayerController>();
  final likedSongs = context.read<LikedSongsController>();
  final downloads = context.read<DownloadManager>();
  final playlists = context.read<PlaylistsController>();

  final isLiked = likedSongs.isLiked(song.videoId);
  final task = downloads.taskFor(song.videoId);
  final isDownloaded = task?.status == DownloadStatus.done;

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useRootNavigator: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: CachedNetworkImage(
                      imageUrl: song.thumbnailUrl.isNotEmpty
                          ? song.thumbnailUrl
                          : song.highResThumb,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      errorWidget: (c, u, e) => Container(
                        width: 48,
                        height: 48,
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.music_note_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          song.artist,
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
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.queue_play_next_rounded),
              title: const Text('Play next'),
              onTap: () {
                Navigator.of(ctx).pop();
                player.playNext(song);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Playing "${song.title}" next')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_to_queue_rounded),
              title: const Text('Add to queue'),
              onTap: () {
                Navigator.of(ctx).pop();
                player.addToQueue(song);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Added "${song.title}" to queue')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('Add to playlist'),
              onTap: () {
                Navigator.of(ctx).pop();
                showAddToPlaylistSheet(context, [song]);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_rounded),
              title: const Text('Share'),
              onTap: () {
                Navigator.of(ctx).pop();
                showShareStudio(context, song: song);
              },
            ),
            ListTile(
              leading: Icon(
                isLiked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: isLiked ? theme.colorScheme.primary : null,
              ),
              title: Text(
                isLiked ? 'Remove from Liked Songs' : 'Add to Liked Songs',
              ),
              onTap: () async {
                Navigator.of(ctx).pop();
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
            if (!isDownloaded && !song.isLocal)
              ListTile(
                leading: const Icon(Icons.download_rounded),
                title: const Text('Download'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  triggerSongDownload(
                    context,
                    song,
                    onViewDownloads: onViewDownloads,
                  );
                },
              ),
            if (playlistId != null)
              ListTile(
                leading: Icon(
                  Icons.playlist_remove_rounded,
                  color: theme.colorScheme.error,
                ),
                title: Text(
                  'Remove from playlist',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await playlists.removeSong(playlistId, song.videoId);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Removed "${song.title}" from playlist'),
                    ),
                  );
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}
