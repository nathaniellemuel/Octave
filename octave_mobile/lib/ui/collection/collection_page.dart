import 'dart:math';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/innertube/music_repository.dart';
import '../../core/models/music_models.dart';
import '../../core/player/player_controller.dart';
import '../widgets/download_action.dart';
import '../widgets/song_tile.dart';

class CollectionPage extends StatefulWidget {
  const CollectionPage({
    super.key,
    required this.collection,
    this.onViewDownloads,
  });

  final MusicCollection collection;
  final VoidCallback? onViewDownloads;

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  late Future<CollectionDetail> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<MusicRepository>().collection(widget.collection.browseId);
  }

  void _reload() {
    setState(() {
      _future = context
          .read<MusicRepository>()
          .collection(widget.collection.browseId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final player = context.read<PlayerController>();

    return Scaffold(
      body: FutureBuilder<CollectionDetail>(
        future: _future,
        builder: (context, snapshot) {
          final detail = snapshot.data;
          final title = detail?.title ?? widget.collection.title;
          final subtitle = (detail?.subtitle.isNotEmpty == true)
              ? detail!.subtitle
              : widget.collection.subtitle;
          final thumb = (detail?.highResThumb.isNotEmpty == true)
              ? detail!.highResThumb
              : widget.collection.highResThumb;
          final songs = detail?.songs ?? const <Song>[];

          return CustomScrollView(
            slivers: [
              SliverAppBar.large(
                title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: CachedNetworkImage(
                          imageUrl: thumb,
                          width: 210,
                          height: 210,
                          fit: BoxFit.cover,
                          placeholder: (c, u) => Container(
                            width: 210,
                            height: 210,
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: const Icon(Icons.album_rounded, size: 64),
                          ),
                          errorWidget: (c, u, e) => Container(
                            width: 210,
                            height: 210,
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: const Icon(Icons.album_rounded, size: 64),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: songs.isEmpty
                                ? null
                                : () => player.playSongs(songs, startIndex: 0),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Play'),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: songs.isEmpty
                                ? null
                                : () {
                                    final shuffled = List<Song>.from(songs)
                                      ..shuffle(Random());
                                    player.playSongs(shuffled, startIndex: 0);
                                  },
                            icon: const Icon(Icons.shuffle_rounded),
                            label: const Text('Shuffle'),
                          ),
                          OutlinedButton.icon(
                            onPressed: songs.isEmpty
                                ? null
                                : () => triggerBatchDownload(
                                      context,
                                      songs,
                                      onViewDownloads: widget.onViewDownloads,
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
              if (snapshot.connectionState == ConnectionState.waiting)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (snapshot.hasError)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Failed to load tracks: ${snapshot.error}'),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                          onPressed: _reload,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              else if (songs.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: Text('No tracks found')),
                )
              else
                SliverList.builder(
                  itemCount: songs.length,
                  itemBuilder: (ctx, i) => SongTile(
                    song: songs[i],
                    showIndex: i,
                    showLikeButton: false,
                    onViewDownloads: widget.onViewDownloads,
                    onTap: () => player.playSongs(songs, startIndex: i),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          );
        },
      ),
    );
  }
}
