import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/music_models.dart';
import '../../core/player/player_controller.dart';
import '../widgets/song_artwork.dart';
import 'now_playing_page.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, this.onViewDownloads});

  final VoidCallback? onViewDownloads;

  void _openNowPlaying(BuildContext context) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black54,
        transitionDuration: const Duration(milliseconds: 360),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (ctx, anim, secAnim) =>
            NowPlayingPage(onViewDownloads: onViewDownloads),
        transitionsBuilder: (ctx, anim, secAnim, child) {
          final curved = CurvedAnimation(
            parent: anim,
            curve: Curves.easeOutExpo,
            reverseCurve: Curves.easeInCubic,
          );
          final slide = Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved);
          final fade = Tween<double>(begin: 0.9, end: 1.0).animate(curved);
          final radius = Tween<double>(begin: 24, end: 0).animate(curved);
          return FadeTransition(
            opacity: fade,
            child: SlideTransition(
              position: slide,
              child: AnimatedBuilder(
                animation: radius,
                builder: (c, ch) => ClipRRect(
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(radius.value),
                  ),
                  child: ch,
                ),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerController>();
    final song = player.current;

    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: song == null
          ? const SizedBox.shrink()
          : _buildBar(context, player, song),
    );
  }

  Widget _buildBar(BuildContext context, PlayerController player, Song song) {
    final theme = Theme.of(context);
    final totalMs = player.duration.inMilliseconds;
    final posMs = player.position.inMilliseconds;
    final progress = totalMs > 0 ? (posMs / totalMs).clamp(0.0, 1.0) : 0.0;

    return GestureDetector(
      onTap: () => _openNowPlaying(context),
      onVerticalDragEnd: (details) {
        if ((details.primaryVelocity ?? 0) < -150) {
          _openNowPlaying(context);
        }
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Material(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          elevation: 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                child: Row(
                  children: [
                    Hero(
                      tag: 'artwork-${song.videoId}',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SongArtwork.fromSong(
                          song,
                          width: 44,
                          height: 44,
                          placeholderIconSize: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            player.ad ? 'Skipping ad…' : song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: player.ad
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (player.buffering)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else
                      IconButton(
                        tooltip: player.playing ? 'Pause' : 'Play',
                        icon: Icon(
                          player.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        onPressed: player.togglePlay,
                      ),
                    IconButton(
                      tooltip: 'Next',
                      icon: const Icon(Icons.skip_next_rounded),
                      onPressed: player.next,
                    ),
                  ],
                ),
              ),
              LinearProgressIndicator(
                value: player.buffering ? null : progress,
                minHeight: 2.5,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
