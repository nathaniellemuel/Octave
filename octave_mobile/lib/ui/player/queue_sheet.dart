import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/player/player_controller.dart';

class QueueSheet extends StatelessWidget {
  const QueueSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final player = context.watch<PlayerController>();
    final queue = player.queue;

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (ctx, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  Text(
                    'Up next',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '(${queue.length})',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: queue.isEmpty
                  ? const Center(child: Text('Queue is empty'))
                  : ReorderableListView.builder(
                      scrollController: scrollController,
                      itemCount: queue.length,
                      onReorderItem: (oldIndex, newIndex) {
                        player.reorder(
                          oldIndex,
                          newIndex > oldIndex ? newIndex + 1 : newIndex,
                        );
                      },
                      itemBuilder: (ctx, i) {
                        final song = queue[i];
                        final isCurrent = i == player.index;
                        return Dismissible(
                          key: ValueKey('q-${song.videoId}-$i'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            color: theme.colorScheme.errorContainer,
                            child: Icon(
                              Icons.delete_outline_rounded,
                              color: theme.colorScheme.onErrorContainer,
                            ),
                          ),
                          onDismissed: (_) => player.removeAt(i),
                          child: ListTile(
                            selected: isCurrent,
                            selectedTileColor: theme
                                .colorScheme.secondaryContainer
                                .withValues(alpha: 0.45),
                            onTap: () => player.playAt(i),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: CachedNetworkImage(
                                imageUrl: song.thumbnailUrl.isNotEmpty
                                    ? song.thumbnailUrl
                                    : song.highResThumb,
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
                            title: Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: isCurrent
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                            subtitle: Text(
                              song.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: ReorderableDragStartListener(
                              index: i,
                              child: const Icon(Icons.drag_handle_rounded),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
