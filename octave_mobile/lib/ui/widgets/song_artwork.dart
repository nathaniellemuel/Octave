import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/models/music_models.dart';

class SongArtwork extends StatefulWidget {
  const SongArtwork({
    super.key,
    required this.urls,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.placeholderIconSize = 28,
    this.filterQuality = FilterQuality.high,
  });

  factory SongArtwork.fromSong(
    Song song, {
    Key? key,
    double? width,
    double? height,
    BoxFit fit = BoxFit.cover,
    BorderRadius? borderRadius,
    double placeholderIconSize = 28,
    FilterQuality filterQuality = FilterQuality.high,
  }) {
    return SongArtwork(
      key: key,
      urls: song.artworkFallbackUrls,
      width: width,
      height: height,
      fit: fit,
      borderRadius: borderRadius,
      placeholderIconSize: placeholderIconSize,
      filterQuality: filterQuality,
    );
  }

  final List<String> urls;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final double placeholderIconSize;
  final FilterQuality filterQuality;

  @override
  State<SongArtwork> createState() => _SongArtworkState();
}

class _SongArtworkState extends State<SongArtwork> {
  int _urlIndex = 0;

  @override
  void didUpdateWidget(covariant SongArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameUrls(oldWidget.urls, widget.urls)) {
      _urlIndex = 0;
    }
  }

  bool _sameUrls(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Widget _placeholder(ThemeData theme) {
    return Container(
      width: widget.width,
      height: widget.height,
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.music_note_rounded,
          size: widget.placeholderIconSize,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Widget content;

    if (widget.urls.isEmpty || _urlIndex >= widget.urls.length) {
      content = _placeholder(theme);
    } else {
      final activeUrl = widget.urls[_urlIndex];
      content = CachedNetworkImage(
        imageUrl: activeUrl,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        filterQuality: widget.filterQuality,
        fadeInDuration: const Duration(milliseconds: 220),
        fadeInCurve: Curves.easeOutCubic,
        fadeOutDuration: const Duration(milliseconds: 120),
        placeholder: (ctx, url) => _placeholder(theme),
        errorWidget: (ctx, url, err) {
          if (_urlIndex + 1 < widget.urls.length) {
            final nextIndex = _urlIndex + 1;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _urlIndex < nextIndex) {
                setState(() => _urlIndex = nextIndex);
              }
            });
          }
          return _placeholder(theme);
        },
      );
    }

    if (widget.borderRadius != null) {
      return ClipRRect(
        borderRadius: widget.borderRadius!,
        child: content,
      );
    }
    return content;
  }
}
