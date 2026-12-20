import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/player/player_controller.dart';
import '../../core/stats/listening_stats_controller.dart';
import '../widgets/song_tile.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, this.onViewDownloads});

  final VoidCallback? onViewDownloads;

  static List<PlayEvent> sortEvents(
    List<PlayEvent> events, {
    required bool newestFirst,
  }) {
    final sorted = List<PlayEvent>.from(events);
    sorted.sort(
      (a, b) => newestFirst
          ? b.timestamp.compareTo(a.timestamp)
          : a.timestamp.compareTo(b.timestamp),
    );
    return sorted;
  }

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  String _query = '';
  bool _newestFirst = true;

  String _bucketLabel(DateTime dt, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(date).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return 'This week';
    return 'Earlier';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = context.watch<ListeningStatsController>();
    final player = context.read<PlayerController>();
    final now = DateTime.now();

    final filtered = _query.trim().isEmpty
        ? stats.events
        : stats.events.where((e) {
            final q = _query.toLowerCase();
            return e.song.title.toLowerCase().contains(q) ||
                e.song.artist.toLowerCase().contains(q);
          }).toList();

    final sorted = HistoryPage.sortEvents(
      filtered,
      newestFirst: _newestFirst,
    );

    final groups = <String, List<PlayEvent>>{};
    for (final ev in sorted) {
      final label = _bucketLabel(ev.timestamp, now);
      groups.putIfAbsent(label, () => []).add(ev);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          if (stats.events.isNotEmpty)
            IconButton(
              tooltip: 'Clear history',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Clear listening history?'),
                    content: const Text(
                      'This removes all listening history and resets statistics on this device.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await stats.clearHistory();
                }
              },
            ),
        ],
      ),
      body: stats.events.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.history_rounded,
                      size: 60,
                      color: theme.colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'No listening history yet',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Songs you listen to will show up here.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                  child: SearchBar(
                    hintText: 'Filter history',
                    leading: const Icon(Icons.search_rounded),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                  child: Row(
                    children: [
                      Text(
                        '${sorted.length} ${sorted.length == 1 ? 'play' : 'plays'}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(
                          _newestFirst
                              ? Icons.arrow_downward_rounded
                              : Icons.arrow_upward_rounded,
                          size: 16,
                        ),
                        label: Text(_newestFirst ? 'Newest' : 'Oldest'),
                        onPressed: () =>
                            setState(() => _newestFirst = !_newestFirst),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('No matching songs'))
                      : ListView(
                          padding: const EdgeInsets.only(bottom: 100),
                          children: [
                            for (final entry in groups.entries) ...[
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 14, 16, 6),
                                child: Text(
                                  entry.key,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              for (final ev in entry.value)
                                SongTile(
                                  song: ev.song,
                                  onViewDownloads: widget.onViewDownloads,
                                  onTap: () => player.playSong(ev.song),
                                ),
                            ],
                          ],
                        ),
                ),
              ],
            ),
    );
  }
}
