import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/download/download_manager.dart';
import '../../core/library/liked_songs_controller.dart';
import '../../core/library/playlists_controller.dart';
import '../../core/stats/listening_stats_controller.dart';
import '../widgets/playlist_sheets.dart';
import 'playlist_detail_page.dart';

enum _LibraryFilter { all, playlists, liked, downloaded }

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.tabNotifier,
  });

  final ValueNotifier<int> tabNotifier;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  _LibraryFilter _filter = _LibraryFilter.all;
  bool _gridView = true;

  @override
  void initState() {
    super.initState();
    widget.tabNotifier.addListener(_onExternalTrigger);
  }

  void _onExternalTrigger() {
    if (!mounted) return;
    final target = widget.tabNotifier.value;
    if (target == 1) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const DownloadedSongsPage()),
      );
      widget.tabNotifier.value = 0;
    }
  }

  @override
  void dispose() {
    widget.tabNotifier.removeListener(_onExternalTrigger);
    super.dispose();
  }

  void _openDownloads() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const DownloadedSongsPage()),
    );
  }

  void _openLiked() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LikedSongsPage(onViewDownloads: _openDownloads),
      ),
    );
  }

  void _openTop100() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TopSongsPage(onViewDownloads: _openDownloads),
      ),
    );
  }

  void _openPlaylist(String id) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserPlaylistPage(
          playlistId: id,
          onViewDownloads: _openDownloads,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final likedCount = context.watch<LikedSongsController>().songs.length;
    final downloads = context.watch<DownloadManager>();
    final downloadedCount = downloads.completedTasks.length;
    final activeDownloads = downloads.activeTasks.length;
    final topCount =
        context.watch<ListeningStatsController>().topSongs(StatsRange.allTime).length;
    final userPlaylists = context.watch<PlaylistsController>().playlists;

    final entries = <_LibraryEntry>[];

    if (_filter == _LibraryFilter.all || _filter == _LibraryFilter.liked) {
      entries.add(
        _LibraryEntry(
          title: 'Liked',
          subtitle: likedCount > 0
              ? 'Favorite songs • $likedCount'
              : 'Favorite songs',
          coverBuilder: (size) => _SmartArtwork(
            size: size,
            colors: const [Color(0xFFFF1744), Color(0xFFFF4081), Color(0xFFD500F9)],
            icon: Icons.favorite_rounded,
            iconColor: const Color(0xFF560027),
          ),
          onTap: _openLiked,
        ),
      );
    }

    if (_filter == _LibraryFilter.all || _filter == _LibraryFilter.downloaded) {
      entries.add(
        _LibraryEntry(
          title: 'Downloaded',
          subtitle: activeDownloads > 0
              ? '$activeDownloads active • $downloadedCount offline'
              : downloadedCount > 0
                  ? 'Offline songs • $downloadedCount'
                  : 'Offline songs',
          coverBuilder: (size) => _SmartArtwork(
            size: size,
            colors: const [Color(0xFFFFCA28), Color(0xFFFF9800), Color(0xFFFF6D00)],
            icon: Icons.download_rounded,
            iconColor: const Color(0xFF4E2600),
          ),
          onTap: _openDownloads,
        ),
      );
    }

    if (_filter == _LibraryFilter.all) {
      entries.add(
        _LibraryEntry(
          title: 'My top 100',
          subtitle: topCount > 0 ? 'Your top songs • $topCount' : 'Your top songs',
          coverBuilder: (size) => _SmartArtwork(
            size: size,
            colors: const [Color(0xFF69F0AE), Color(0xFF00E676), Color(0xFF76FF03)],
            icon: Icons.trending_up_rounded,
            iconColor: const Color(0xFF003D1A),
          ),
          onTap: _openTop100,
        ),
      );
    }

    if (_filter == _LibraryFilter.all || _filter == _LibraryFilter.playlists) {
      for (final pl in userPlaylists) {
        entries.add(
          _LibraryEntry(
            title: pl.name,
            subtitle:
                '${pl.songs.length} ${pl.songs.length == 1 ? 'song' : 'songs'}',
            coverBuilder: (size) => PlaylistCollageCover(
              songs: pl.songs,
              coverImagePath: pl.coverImagePath,
              size: size,
              borderRadius: size > 80 ? 18 : 12,
            ),
            onTap: () => _openPlaylist(pl.id),
          ),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        actions: [
          IconButton(
            tooltip: _gridView ? 'List view' : 'Grid view',
            icon: Icon(
              _gridView ? Icons.view_list_rounded : Icons.grid_view_rounded,
            ),
            onPressed: () => setState(() => _gridView = !_gridView),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await showCreatePlaylistDialog(context);
          if (created != null && mounted) {
            _openPlaylist(created.id);
          }
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New playlist'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 46,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              children: [
                _filterChip('All', _LibraryFilter.all),
                const SizedBox(width: 8),
                _filterChip('Playlists', _LibraryFilter.playlists),
                const SizedBox(width: 8),
                _filterChip('Liked', _LibraryFilter.liked),
                const SizedBox(width: 8),
                _filterChip('Downloaded', _LibraryFilter.downloaded),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Text(
                      'No playlists yet. Tap "New playlist" to create one.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : _gridView
                    ? GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 16,
                          childAspectRatio: 0.72,
                        ),
                        itemCount: entries.length,
                        itemBuilder: (ctx, i) => _GridLibraryTile(entry: entries[i]),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 120),
                        itemCount: entries.length,
                        itemBuilder: (ctx, i) {
                          final e = entries[i];
                          return ListTile(
                            onTap: e.onTap,
                            leading: e.coverBuilder(54),
                            title: Text(
                              e.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              e.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, _LibraryFilter value) {
    return FilterChip(
      label: Text(label),
      selected: _filter == value,
      onSelected: (_) => setState(() => _filter = value),
    );
  }
}

class _LibraryEntry {
  const _LibraryEntry({
    required this.title,
    required this.subtitle,
    required this.coverBuilder,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final Widget Function(double size) coverBuilder;
  final VoidCallback onTap;
}

class _GridLibraryTile extends StatelessWidget {
  const _GridLibraryTile({required this.entry});

  final _LibraryEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: entry.onTap,
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          final size = constraints.maxWidth;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              entry.coverBuilder(size),
              const SizedBox(height: 8),
              Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                entry.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SmartArtwork extends StatelessWidget {
  const _SmartArtwork({
    required this.size,
    required this.colors,
    required this.icon,
    required this.iconColor,
  });

  final double size;
  final List<Color> colors;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final radius = size > 80 ? 18.0 : 12.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _WaveArtworkPainter(colors: colors),
          child: Center(
            child: Icon(
              icon,
              size: size * 0.44,
              color: iconColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _WaveArtworkPainter extends CustomPainter {
  const _WaveArtworkPainter({required this.colors});

  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    final blob1 = Paint()..color = Colors.white.withValues(alpha: 0.22);
    final path1 = Path()
      ..moveTo(0, size.height * 0.32)
      ..quadraticBezierTo(
        size.width * 0.35,
        size.height * 0.1,
        size.width * 0.55,
        size.height * 0.52,
      )
      ..quadraticBezierTo(
        size.width * 0.72,
        size.height * 0.85,
        size.width,
        size.height * 0.65,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path1, blob1);

    final blob2 = Paint()..color = Colors.black.withValues(alpha: 0.1);
    canvas.drawCircle(
      Offset(size.width * 0.85, size.height * 0.18),
      size.width * 0.28,
      blob2,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveArtworkPainter oldDelegate) =>
      oldDelegate.colors != colors;
}
