import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../../core/innertube/music_repository.dart';
import '../../core/models/music_models.dart';
import '../../core/player/player_controller.dart';
import '../../core/search/search_history_controller.dart';
import '../collection/collection_page.dart';
import '../widgets/playlist_sheets.dart';
import '../widgets/song_artwork.dart';
import '../widgets/song_tile.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.onViewDownloads});

  final VoidCallback? onViewDownloads;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _queryController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  SearchFilter _filter = SearchFilter.songs;
  List<String> _suggestions = const [];
  SearchResults? _results;
  bool _loading = false;
  bool _showSuggestions = false;
  String? _error;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _suggestions = const [];
        _showSuggestions = false;
      });
      return;
    }
    setState(() => _showSuggestions = true);
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final list = await context.read<MusicRepository>().suggestions(value);
        if (!mounted) return;
        setState(() => _suggestions = list);
      } catch (_) {}
    });
  }

  Future<void> _submit(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    _queryController.text = trimmed;
    _focusNode.unfocus();
    unawaited(context.read<SearchHistoryController>().add(trimmed));
    setState(() {
      _showSuggestions = false;
      _loading = true;
      _error = null;
    });
    try {
      final res =
          await context.read<MusicRepository>().search(trimmed, _filter);
      if (!mounted) return;
      setState(() {
        _results = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _setFilter(SearchFilter filter) {
    if (_filter == filter) return;
    setState(() => _filter = filter);
    if (_queryController.text.trim().isNotEmpty) {
      _submit(_queryController.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Search'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: SearchBar(
              controller: _queryController,
              focusNode: _focusNode,
              hintText: 'Search songs, artists, albums',
              leading: const Icon(Icons.search_rounded),
              trailing: [
                if (_queryController.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _queryController.clear();
                      setState(() {
                        _suggestions = const [];
                        _results = null;
                        _showSuggestions = false;
                        _error = null;
                      });
                    },
                  ),
              ],
              onChanged: _onChanged,
              onSubmitted: _submit,
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Songs'),
                  selected: _filter == SearchFilter.songs,
                  onSelected: (_) => _setFilter(SearchFilter.songs),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Albums'),
                  selected: _filter == SearchFilter.albums,
                  onSelected: (_) => _setFilter(SearchFilter.albums),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Playlists'),
                  selected: _filter == SearchFilter.playlists,
                  onSelected: (_) => _setFilter(SearchFilter.playlists),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Podcasts'),
                  selected: _filter == SearchFilter.podcasts,
                  onSelected: (_) => _setFilter(SearchFilter.podcasts),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _buildBody(theme)),
        ],
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_showSuggestions && _suggestions.isNotEmpty) {
      return ListView.builder(
        itemCount: _suggestions.length,
        itemBuilder: (ctx, i) {
          final text = _suggestions[i];
          return ListTile(
            leading: const Icon(Icons.search_rounded),
            title: Text(text),
            trailing: IconButton(
              icon: const Icon(Icons.north_west_rounded, size: 18),
              onPressed: () {
                _queryController.text = text;
                _queryController.selection = TextSelection.fromPosition(
                  TextPosition(offset: text.length),
                );
                _onChanged(text);
              },
            ),
            onTap: () => _submit(text),
          );
        },
      );
    }

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Search failed: $_error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () => _submit(_queryController.text),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final results = _results;
    if (results == null) {
      final history = context.watch<SearchHistoryController>();
      final recentSongs = history.recentSongs;
      final recentQueries = history.queries;
      if (recentSongs.isNotEmpty || recentQueries.isNotEmpty) {
        final player = context.read<PlayerController>();
        return ListView(
          padding: const EdgeInsets.only(bottom: 108),
          children: [
            if (recentSongs.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'From recent searches',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Clear recent songs',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: history.clearRecentSongs,
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 186,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: recentSongs.length,
                  separatorBuilder: (c, i) => const SizedBox(width: 12),
                  itemBuilder: (ctx, i) {
                    final song = recentSongs[i];
                    return SizedBox(
                      width: 128,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          unawaited(history.addRecentSong(song));
                          player.playSong(song);
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: CachedNetworkImage(
                                imageUrl: song.highResThumb.isNotEmpty
                                    ? song.highResThumb
                                    : song.thumbnailUrl,
                                width: 128,
                                height: 128,
                                fit: BoxFit.cover,
                                errorWidget: (c, u, e) => Container(
                                  width: 128,
                                  height: 128,
                                  color: theme.colorScheme.surfaceContainerHighest,
                                  child: const Icon(Icons.music_note_rounded),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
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
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (recentQueries.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Recent searches',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Clear recent searches',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: history.clear,
                    ),
                  ],
                ),
              ),
              for (final q in recentQueries)
                Dismissible(
                  key: ValueKey('recent-query-$q'),
                  direction: DismissDirection.endToStart,
                  onDismissed: (_) => history.remove(q),
                  background: Container(
                    color: theme.colorScheme.errorContainer,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                  child: ListTile(
                    leading: const Icon(Icons.history_rounded),
                    title: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => _submit(q),
                    trailing: IconButton(
                      tooltip: 'Insert query',
                      icon: const Icon(Icons.north_west_rounded, size: 18),
                      onPressed: () {
                        _queryController.text = q;
                        _queryController.selection = TextSelection.fromPosition(
                          TextPosition(offset: q.length),
                        );
                        _focusNode.requestFocus();
                        _onChanged(q);
                      },
                    ),
                  ),
                ),
            ],
          ],
        );
      }

      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.graphic_eq_rounded,
              size: 56,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 12),
            Text(
              'Search music',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    if (results.isEmpty) {
      return const Center(child: Text('No results found'));
    }

    if (_filter == SearchFilter.songs || _filter == SearchFilter.podcasts) {
      final history = context.read<SearchHistoryController>();
      final player = context.read<PlayerController>();
      final top = results.songs.first;
      final rest = results.songs.skip(1).toList();
      final isPodcast = _filter == SearchFilter.podcasts;

      return CustomScrollView(
        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Text(
                'Top results',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _TopSongResultCard(
              song: top,
              kindLabel: isPodcast ? 'Podcast' : 'Song',
              onPlay: () {
                unawaited(history.addRecentSong(top));
                player.playSong(top);
              },
              onSave: () => showAddToPlaylistSheet(context, [top]),
              onMore: () => showSongOptionsSheet(
                context,
                top,
                onViewDownloads: widget.onViewDownloads,
              ),
            ),
          ),
          if (rest.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
                child: Text(
                  isPodcast ? 'Episodes' : 'Tracks',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.only(bottom: 100),
              sliver: SliverList.builder(
                addAutomaticKeepAlives: false,
                itemCount: rest.length,
                itemBuilder: (ctx, i) {
                  final song = rest[i];
                  return SongTile(
                    song: song,
                    showLikeButton: false,
                    onViewDownloads: widget.onViewDownloads,
                    onTap: () {
                      unawaited(history.addRecentSong(song));
                      player.playSong(song);
                    },
                  );
                },
              ),
            ),
          ] else
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      );
    }

    final topCol = results.collections.first;
    final restCols = results.collections.skip(1).toList();
    final isAlbum = _filter == SearchFilter.albums;

    return CustomScrollView(
      scrollCacheExtent: const ScrollCacheExtent.pixels(600),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Text(
              'Top results',
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: _TopCollectionResultCard(
            collection: topCol,
            kindLabel: isAlbum ? 'Album' : 'Playlist',
            onOpen: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CollectionPage(
                    collection: topCol,
                    onViewDownloads: widget.onViewDownloads,
                  ),
                ),
              );
            },
          ),
        ),
        if (restCols.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
              child: Text(
                isAlbum ? 'Albums' : 'Playlists',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 100),
            sliver: SliverList.builder(
              addAutomaticKeepAlives: false,
              itemCount: restCols.length,
              itemBuilder: (ctx, i) {
                final col = restCols[i];
                return ListTile(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CollectionPage(
                          collection: col,
                          onViewDownloads: widget.onViewDownloads,
                        ),
                      ),
                    );
                  },
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: CachedNetworkImage(
                      imageUrl: col.thumbnailUrl.isNotEmpty
                          ? col.thumbnailUrl
                          : col.highResThumb,
                      width: 52,
                      height: 52,
                      fit: BoxFit.cover,
                      errorWidget: (c, u, e) => Container(
                        width: 52,
                        height: 52,
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.album_rounded),
                      ),
                    ),
                  ),
                  title: Text(
                    col.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    col.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                );
              },
            ),
          ),
        ] else
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
      ],
    );
  }
}

class _TopSongResultCard extends StatelessWidget {
  const _TopSongResultCard({
    required this.song,
    required this.kindLabel,
    required this.onPlay,
    required this.onSave,
    required this.onMore,
  });

  final Song song;
  final String kindLabel;
  final VoidCallback onPlay;
  final VoidCallback onSave;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final subtitleParts = <String>[
      kindLabel,
      if (song.artist.isNotEmpty) song.artist,
      if (song.durationLabel.isNotEmpty) song.durationLabel,
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPlay,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SongArtwork.fromSong(
                        song,
                        width: 68,
                        height: 68,
                        placeholderIconSize: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            subtitleParts.join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'More options',
                      icon: const Icon(Icons.more_vert_rounded),
                      onPressed: onMore,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        onPressed: onPlay,
                        icon: const Icon(Icons.play_arrow_rounded, size: 20),
                        label: const Text('Play'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        onPressed: onSave,
                        icon: const Icon(Icons.playlist_add_rounded, size: 20),
                        label: const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopCollectionResultCard extends StatelessWidget {
  const _TopCollectionResultCard({
    required this.collection,
    required this.kindLabel,
    required this.onOpen,
  });

  final MusicCollection collection;
  final String kindLabel;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final subtitleParts = <String>[
      kindLabel,
      if (collection.subtitle.isNotEmpty) collection.subtitle,
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: CachedNetworkImage(
                        imageUrl: collection.highResThumb.isNotEmpty
                            ? collection.highResThumb
                            : collection.thumbnailUrl,
                        width: 68,
                        height: 68,
                        fit: BoxFit.cover,
                        errorWidget: (c, u, e) => Container(
                          width: 68,
                          height: 68,
                          color: cs.surfaceContainerHighest,
                          child: const Icon(Icons.album_rounded, size: 28),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            collection.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            subtitleParts.join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  onPressed: onOpen,
                  icon: const Icon(Icons.open_in_new_rounded, size: 19),
                  label: const Text('Open'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
