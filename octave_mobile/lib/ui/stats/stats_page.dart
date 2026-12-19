import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/player/player_controller.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/stats/listening_stats_controller.dart';
import '../wrapped/wrapped_page.dart';

class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  StatsRange _range = StatsRange.month;

  String _rangeLabel(StatsRange r) => switch (r) {
    StatsRange.week => '1 Week',
    StatsRange.month => '1 Month',
    StatsRange.year => '1 Year',
    StatsRange.allTime => 'All Time',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final stats = context.watch<ListeningStatsController>();
    final settings = context.watch<SettingsController>();
    final player = context.read<PlayerController>();

    final totalSec = stats.totalSeconds(_range);
    final totalPlays = stats.totalPlays(_range);
    final uniqueArtists = stats.uniqueArtistCount(_range);
    final topSongs = stats.topSongs(_range, limit: 20);
    final topArtists = stats.topArtists(_range, limit: 15);
    final year = DateTime.now().year;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistics'),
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
                      'This will reset your play counts, top songs, and Wrapped stats on this device.',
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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          Material(
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(
                    builder: (_) => WrappedPage(year: year),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: cs.tertiary,
                      child: Icon(Icons.auto_awesome_rounded, color: cs.onTertiary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your $year Wrapped',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: cs.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Replay your yearly highlights',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onPrimaryContainer.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: cs.onPrimaryContainer),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Icon(
                settings.wrappedDismissedYear == year
                    ? Icons.visibility_off_outlined
                    : Icons.home_outlined,
                color: settings.wrappedDismissedYear == year
                    ? cs.onSurfaceVariant
                    : cs.primary,
              ),
              title: Text(
                settings.wrappedDismissedYear == year
                    ? 'Wrapped card hidden on Home'
                    : 'Wrapped card on Home',
              ),
              subtitle: Text(
                settings.wrappedDismissedYear == year
                    ? 'Bring your $year Wrapped card back to Home'
                    : 'Shown on Home during December',
              ),
              trailing: settings.wrappedDismissedYear == year
                  ? FilledButton.tonal(
                      onPressed: () async {
                        await settings.restoreWrappedOnHome();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Your $year Wrapped card is back on Home',
                            ),
                          ),
                        );
                      },
                      child: const Text('Show on Home'),
                    )
                  : Switch(
                      value: true,
                      onChanged: (show) async {
                        if (show) {
                          await settings.restoreWrappedOnHome();
                        } else {
                          await settings.dismissWrappedForYear(year);
                        }
                      },
                    ),
            ),
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final r in StatsRange.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(_rangeLabel(r)),
                      selected: _range == r,
                      onSelected: (_) => setState(() => _range = r),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Icon(
                settings.wrappedDismissedYear == year
                    ? Icons.visibility_off_outlined
                    : Icons.home_outlined,
                color: settings.wrappedDismissedYear == year
                    ? cs.onSurfaceVariant
                    : cs.primary,
              ),
              title: Text(
                settings.wrappedDismissedYear == year
                    ? 'Wrapped card hidden on Home'
                    : 'Wrapped card on Home',
              ),
              subtitle: Text(
                settings.wrappedDismissedYear == year
                    ? 'Bring your $year Wrapped card back to Home'
                    : 'Shown on Home during December',
              ),
              trailing: settings.wrappedDismissedYear == year
                  ? FilledButton.tonal(
                      onPressed: () async {
                        await settings.restoreWrappedOnHome();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Your $year Wrapped card is back on Home',
                            ),
                          ),
                        );
                      },
                      child: const Text('Show on Home'),
                    )
                  : Switch(
                      value: true,
                      onChanged: (show) async {
                        if (show) {
                          await settings.restoreWrappedOnHome();
                        } else {
                          await settings.dismissWrappedForYear(year);
                        }
                      },
                    ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  icon: Icons.schedule_rounded,
                  value: ListeningStatsController.formatDuration(totalSec),
                  label: 'Play time',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  icon: Icons.play_circle_outline_rounded,
                  value: '$totalPlays',
                  label: 'Plays',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  icon: Icons.people_outline_rounded,
                  value: '$uniqueArtists',
                  label: 'Artists',
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'Most played songs',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (topSongs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'No listening data in this period yet.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            for (int i = 0; i < topSongs.length; i++)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                onTap: () => player.playSongs(
                  topSongs.map((e) => e.song).toList(),
                  startIndex: i,
                ),
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${i + 1}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: cs.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: CachedNetworkImage(
                        imageUrl: topSongs[i].song.thumbnailUrl.isNotEmpty
                            ? topSongs[i].song.thumbnailUrl
                            : topSongs[i].song.highResThumb,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorWidget: (c, u, e) => Container(
                          width: 48,
                          height: 48,
                          color: cs.surfaceContainerHighest,
                          child: const Icon(Icons.music_note_rounded, size: 20),
                        ),
                      ),
                    ),
                  ],
                ),
                title: Text(
                  topSongs[i].song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${topSongs[i].song.artist} • ${topSongs[i].playCount} ${topSongs[i].playCount == 1 ? 'play' : 'plays'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(
                  ListeningStatsController.formatDuration(
                    topSongs[i].totalSeconds,
                  ),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
          if (topArtists.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(
              'Most played artists',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < topArtists.length; i++)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${i + 1}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: cs.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ClipOval(
                      child: CachedNetworkImage(
                        imageUrl: topArtists[i].thumbnailUrl,
                        width: 46,
                        height: 46,
                        fit: BoxFit.cover,
                        errorWidget: (c, u, e) => Container(
                          width: 46,
                          height: 46,
                          color: cs.surfaceContainerHighest,
                          child: const Icon(Icons.person_rounded, size: 20),
                        ),
                      ),
                    ),
                  ],
                ),
                title: Text(
                  topArtists[i].artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${topArtists[i].playCount} ${topArtists[i].playCount == 1 ? 'play' : 'plays'} • ${ListeningStatsController.formatDuration(topArtists[i].totalSeconds)}',
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: Column(
          children: [
            Icon(icon, color: cs.primary, size: 22),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
