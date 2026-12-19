import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../../core/player/player_controller.dart';
import '../../core/stats/listening_stats_controller.dart';
import '../widgets/octave_logo.dart';
import 'wrapped_shapes.dart';

class _WrappedPalette {
  const _WrappedPalette({
    required this.darkBg,
    required this.darkCard,
    required this.lightBg,
    required this.accentSoft,
    required this.accentText,
    required this.pillBg,
    required this.pillText,
    required this.darkInk,
    required this.rayColor,
  });

  final Color darkBg;
  final Color darkCard;
  final Color lightBg;
  final Color accentSoft;
  final Color accentText;
  final Color pillBg;
  final Color pillText;
  final Color darkInk;
  final Color rayColor;

  factory _WrappedPalette.fromScheme(ColorScheme cs) {
    final seed = cs.primary;
    final darkBg = Color.alphaBlend(
      seed.withValues(alpha: 0.24),
      const Color(0xFF3E3548),
    );
    final darkCard = Color.alphaBlend(
      seed.withValues(alpha: 0.16),
      const Color(0xFF282330),
    );
    final lightBg = Color.alphaBlend(
      seed.withValues(alpha: 0.16),
      const Color(0xFFF3DCF2),
    );
    final accentSoft = Color.alphaBlend(
      seed.withValues(alpha: 0.35),
      const Color(0xFFF6C6E7),
    );
    final pillBg = Color.alphaBlend(
      seed.withValues(alpha: 0.14),
      const Color(0xFFEEE8F6),
    );
    final darkInk = Color.alphaBlend(
      seed.withValues(alpha: 0.22),
      const Color(0xFF311F33),
    );
    final rayColor = Color.alphaBlend(
      seed.withValues(alpha: 0.20),
      const Color(0xFFF4ECFA),
    );

    return _WrappedPalette(
      darkBg: darkBg,
      darkCard: darkCard,
      lightBg: lightBg,
      accentSoft: accentSoft,
      accentText: accentSoft,
      pillBg: pillBg,
      pillText: darkInk,
      darkInk: darkInk,
      rayColor: rayColor,
    );
  }
}

class _SlideSpec {
  const _SlideSpec({
    required this.isLight,
    required this.widget,
  });

  final bool isLight;
  final Widget widget;
}

class WrappedPage extends StatefulWidget {
  const WrappedPage({super.key, this.year});

  final int? year;

  @override
  State<WrappedPage> createState() => _WrappedPageState();
}

class _WrappedPageState extends State<WrappedPage>
    with TickerProviderStateMixin {
  static const _shareChannel = MethodChannel('octave/share');
  static const _slideDuration = Duration(seconds: 6);

  final PageController _pageController = PageController();
  final GlobalKey _captureKey = GlobalKey();
  late final AnimationController _storyController;
  PlayerController? _player;
  int _pageIndex = 0;
  int _slideCount = 1;
  bool _isPaused = false;
  bool _isSharing = false;
  bool _isMuted = false;
  bool _startedWrappedAudio = false;

  @override
  void initState() {
    super.initState();
    _storyController = AnimationController(
      vsync: this,
      duration: _slideDuration,
    )..addStatusListener(_onStoryStatus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _player = context.read<PlayerController>();
      final stats = context.read<ListeningStatsController>();
      final topSongs = stats.topSongs(StatsRange.year, limit: 1);
      if (topSongs.isNotEmpty) {
        final top = topSongs.first.song;
        if (_player!.current?.videoId != top.videoId || !_player!.playing) {
          _startedWrappedAudio = true;
          unawaited(_player!.playSong(top, radio: false));
        }
      }
      if (_slideCount > 1) {
        _storyController.forward(from: 0);
      }
    });
  }

  Future<void> _toggleMute() async {
    final next = !_isMuted;
    setState(() => _isMuted = next);
    await _player?.setMuted(next);
  }

  void _onStoryStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    if (_pageIndex + 1 < _slideCount) {
      _goToPage(_pageIndex + 1);
    }
  }

  void _goToPage(int index) {
    if (index < 0 || index >= _slideCount) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPageChanged(int index) {
    setState(() => _pageIndex = index);
    _storyController.stop();
    if (index + 1 < _slideCount) {
      _storyController.value = 0;
      if (!_isPaused && !_isSharing) {
        _storyController.forward();
      }
    } else {
      _storyController.value = 1;
    }
  }

  void _pauseStory() {
    if (_isPaused) return;
    _isPaused = true;
    _storyController.stop();
  }

  void _resumeStory() {
    if (!_isPaused) return;
    _isPaused = false;
    if (!_isSharing && _pageIndex + 1 < _slideCount) {
      _storyController.forward();
    }
  }

  @override
  void dispose() {
    if (_isMuted) {
      unawaited(_player?.setMuted(false));
    }
    if (_startedWrappedAudio) {
      unawaited(_player?.clearPlayback());
    }
    _storyController.removeStatusListener(_onStoryStatus);
    _storyController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  String _toHex(Color color) {
    final argb = color.toARGB32();
    final rgb = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return '#$rgb';
  }

  Future<String?> _captureSlidePng(int year) async {
    final boundary =
        _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) return null;

    final tempDir = await getTemporaryDirectory();
    final sharedDir = Directory('${tempDir.path}/shared');
    if (!await sharedDir.exists()) {
      await sharedDir.create(recursive: true);
    }
    final file = File(
      '${sharedDir.path}/octave_wrapped_${year}_$_pageIndex.png',
    );
    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
    return file.path;
  }

  Future<void> _shareWrapped({required bool toInstagramStory}) async {
    if (_isSharing) return;
    final year = widget.year ?? DateTime.now().year;
    final palette = _WrappedPalette.fromScheme(Theme.of(context).colorScheme);
    final wasRunning = _storyController.isAnimating;
    setState(() => _isSharing = true);
    _storyController.stop();

    try {
      await Future<void>.delayed(const Duration(milliseconds: 40));
      final path = await _captureSlidePng(year);
      if (path == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not capture Wrapped image')),
          );
        }
        return;
      }

      if (toInstagramStory) {
        await _shareChannel.invokeMethod<String>('shareToInstagramStory', {
          'imagePath': path,
          'topColor': _toHex(palette.darkBg),
          'bottomColor': _toHex(palette.darkCard),
          'asSticker': false,
        });
      } else {
        await _shareChannel.invokeMethod<bool>('shareImage', {
          'imagePath': path,
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Share failed: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
        if (wasRunning && !_isPaused && _pageIndex + 1 < _slideCount) {
          _storyController.forward();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final year = widget.year ?? DateTime.now().year;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final palette = _WrappedPalette.fromScheme(cs);
    final stats = context.watch<ListeningStatsController>();

    final plays = stats.totalPlays(StatsRange.year);
    final totalSec = stats.totalSeconds(StatsRange.year);
    final uniqueSongs = stats.uniqueSongCount(StatsRange.year);
    final uniqueArtists = stats.uniqueArtistCount(StatsRange.year);
    final hourly = stats.hourlyPlayCounts(StatsRange.year);
    final peakHour = stats.peakListeningHour(StatsRange.year);
    final peakHourPlays = stats.peakHourPlayCount(StatsRange.year);
    final topSongs = stats.topSongs(StatsRange.year, limit: 5);
    final topArtists = stats.topArtists(StatsRange.year, limit: 5);
    final activeDays = stats.activeDaysInYear(year);
    final streak = stats.longestStreak(year);
    final longestSessionSec = stats.longestSessionSeconds(year);
    final biggest = stats.biggestDay(year);
    final artworks = stats.uniqueArtworks(StatsRange.year, limit: 12);
    final listeningAge = stats.estimatedListeningAge(StatsRange.year);

    if (plays == 0) {
      return Scaffold(
        backgroundColor: cs.surface,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text('$year Wrapped'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const OctaveLogo(size: 72),
                const SizedBox(height: 20),
                Text(
                  'Your $year Wrapped is warming up',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Play a few songs in Octave and come back here to see your top tracks, artists, and listening time.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Start listening'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final specs = <_SlideSpec>[
      _SlideSpec(
        isLight: false,
        widget: _IntroStorySlide(
          palette: palette,
          year: year,
          plays: plays,
          uniqueArtists: uniqueArtists,
          uniqueSongs: uniqueSongs,
          artworks: artworks,
        ),
      ),
      _SlideSpec(
        isLight: false,
        widget: _MinutesDialSlide(
          palette: palette,
          totalSec: totalSec,
          plays: plays,
        ),
      ),
      _SlideSpec(
        isLight: false,
        widget: _PeakHourSlide(
          palette: palette,
          hourly: hourly,
          peakHour: peakHour,
          peakPlays: peakHourPlays,
        ),
      ),
      if (topSongs.isNotEmpty)
        _SlideSpec(
          isLight: false,
          widget: _TopSongVinylSlide(
            palette: palette,
            topSongs: topSongs,
          ),
        ),
      _SlideSpec(
        isLight: true,
        widget: _StreakCalendarSlide(
          palette: palette,
          year: year,
          activeDays: activeDays,
          streakDays: streak.days,
          streakStart: streak.start,
          streakEnd: streak.end,
          longestSessionSec: longestSessionSec,
        ),
      ),
      if (topArtists.isNotEmpty)
        _SlideSpec(
          isLight: false,
          widget: _TopArtistRingsSlide(
            palette: palette,
            topArtists: topArtists,
          ),
        ),
      _SlideSpec(
        isLight: false,
        widget: _ArtistMixSlide(
          palette: palette,
          uniqueArtists: uniqueArtists,
          uniqueSongs: uniqueSongs,
          plays: plays,
          artworks: artworks,
        ),
      ),
      _SlideSpec(
        isLight: false,
        widget: _BiggestDaySlide(
          palette: palette,
          date: biggest.date ?? DateTime.now(),
          plays: biggest.plays,
        ),
      ),
      _SlideSpec(
        isLight: false,
        widget: _ListeningAgeSlide(
          palette: palette,
          age: listeningAge,
          year: year,
        ),
      ),
      _SlideSpec(
        isLight: true,
        widget: _SummaryStorySlide(
          palette: palette,
          year: year,
          plays: plays,
          totalSec: totalSec,
          topArtist: topArtists.isNotEmpty ? topArtists.first.artist : '—',
          topSong: topSongs.isNotEmpty ? topSongs.first.song.title : '—',
          artworks: artworks,
          isSharing: _isSharing,
          onShareIg: () => _shareWrapped(toInstagramStory: true),
          onShareMore: () => _shareWrapped(toInstagramStory: false),
        ),
      ),
    ];

    _slideCount = specs.length;
    final currentIsLight =
        _pageIndex < specs.length ? specs[_pageIndex].isLight : false;
    final chromeFg = currentIsLight ? palette.darkInk : Colors.white;

    return Scaffold(
      backgroundColor: palette.darkBg,
      body: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onLongPressStart: (_) => _pauseStory(),
            onLongPressEnd: (_) => _resumeStory(),
            onTapUp: (details) {
              final width = MediaQuery.sizeOf(context).width;
              if (details.localPosition.dx < width * 0.30) {
                if (_pageIndex > 0) {
                  _goToPage(_pageIndex - 1);
                } else {
                  _storyController.forward(from: 0);
                }
              } else {
                if (_pageIndex + 1 < specs.length) {
                  _goToPage(_pageIndex + 1);
                }
              }
            },
            child: RepaintBoundary(
              key: _captureKey,
              child: PageView(
                controller: _pageController,
                onPageChanged: _onPageChanged,
                children: specs.map((s) => s.widget).toList(),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: AnimatedBuilder(
                      animation: _storyController,
                      builder: (context, _) {
                        return Row(
                          children: [
                            for (int i = 0; i < specs.length; i++)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      minHeight: 3.5,
                                      value: i < _pageIndex
                                          ? 1.0
                                          : i == _pageIndex
                                              ? _storyController.value
                                              : 0.0,
                                      backgroundColor:
                                          chromeFg.withValues(alpha: 0.25),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        chromeFg,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  _ChromeCircleButton(
                    tooltip: _isMuted ? 'Unmute' : 'Mute',
                    icon: _isMuted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    fg: chromeFg,
                    onTap: _toggleMute,
                  ),
                  const SizedBox(width: 6),
                  _ChromeCircleButton(
                    tooltip: 'Share to IG Story',
                    icon: Icons.share_rounded,
                    fg: chromeFg,
                    onTap: _isSharing
                        ? null
                        : () => _shareWrapped(toInstagramStory: true),
                  ),
                  const SizedBox(width: 6),
                  _ChromeCircleButton(
                    tooltip: 'Close',
                    icon: Icons.close_rounded,
                    fg: chromeFg,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChromeCircleButton extends StatelessWidget {
  const _ChromeCircleButton({
    required this.tooltip,
    required this.icon,
    required this.fg,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color fg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: fg.withValues(alpha: 0.14),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 18, color: fg),
          ),
        ),
      ),
    );
  }
}

class _TiltedTag extends StatelessWidget {
  const _TiltedTag({
    required this.text,
    required this.bg,
    required this.fg,
  });

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.025,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: fg,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _RoundedPill extends StatelessWidget {
  const _RoundedPill({
    required this.text,
    required this.bg,
    required this.fg,
  });

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ArtBox extends StatelessWidget {
  const _ArtBox({
    required this.url,
    required this.size,
    required this.fallbackBg,
    required this.fallbackFg,
    this.icon = Icons.music_note_rounded,
  });

  final String? url;
  final double size;
  final Color fallbackBg;
  final Color fallbackFg;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) {
      return Container(
        width: size,
        height: size,
        color: fallbackBg,
        child: Icon(icon, size: size * 0.42, color: fallbackFg),
      );
    }
    return CachedNetworkImage(
      imageUrl: url!,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorWidget: (c, u, e) => Container(
        width: size,
        height: size,
        color: fallbackBg,
        child: Icon(icon, size: size * 0.42, color: fallbackFg),
      ),
    );
  }
}

class _RotatingRankBadge extends StatefulWidget {
  const _RotatingRankBadge({
    required this.bg,
    required this.fg,
  });

  final Color bg;
  final Color fg;

  @override
  State<_RotatingRankBadge> createState() => _RotatingRankBadgeState();
}

class _RotatingRankBadgeState extends State<_RotatingRankBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 58,
      height: 58,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _spin,
            builder: (ctx, child) => Transform.rotate(
              angle: _spin.value * math.pi * 2,
              child: child,
            ),
            child: CustomPaint(
              size: const Size(58, 58),
              painter: ScallopedBadgePainter(
                color: widget.bg,
                lobes: 10,
                depth: 0.11,
              ),
            ),
          ),
          Text(
            '1',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: widget.fg,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _StaggeredEntrance extends StatefulWidget {
  const _StaggeredEntrance({
    required this.child,
    this.delayMs = 0,
  });

  final Widget child;
  final int delayMs;

  @override
  State<_StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<_StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _opacity = curved;
    _slide = Tween<Offset>(
      begin: const Offset(0, 22),
      end: Offset.zero,
    ).animate(curved);

    if (widget.delayMs == 0) {
      _controller.forward();
    } else {
      Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Opacity(
        opacity: _opacity.value,
        child: Transform.translate(offset: _slide.value, child: child),
      ),
      child: widget.child,
    );
  }
}

class _IntroStorySlide extends StatefulWidget {
  const _IntroStorySlide({
    required this.palette,
    required this.year,
    required this.plays,
    required this.uniqueArtists,
    required this.uniqueSongs,
    required this.artworks,
  });

  final _WrappedPalette palette;
  final int year;
  final int plays;
  final int uniqueArtists;
  final int uniqueSongs;
  final List<String> artworks;

  @override
  State<_IntroStorySlide> createState() => _IntroStorySlideState();
}

class _IntroStorySlideState extends State<_IntroStorySlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rot;

  @override
  void initState() {
    super.initState();
    _rot = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
    )..repeat();
  }

  @override
  void dispose() {
    _rot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final art0 = widget.artworks.isNotEmpty ? widget.artworks[0] : null;
    final art1 = widget.artworks.length > 1 ? widget.artworks[1] : art0;
    final art2 = widget.artworks.length > 2 ? widget.artworks[2] : art0;

    return Container(
      color: p.darkBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _rot,
            builder: (ctx, _) => CustomPaint(
              painter: SunburstPainter(
                rotation: _rot.value * math.pi * 2,
                rayColor: p.rayColor,
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 62, 22, 26),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Center(
                      child: SizedBox(
                        width: 310,
                        height: 310,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            Positioned(
                              left: 0,
                              top: 6,
                              child: _StaggeredEntrance(
                                delayMs: 120,
                                child: ClipPath(
                                  clipper: const CloverClipper(),
                                  child: _ArtBox(
                                    url: art1,
                                    size: 102,
                                    fallbackBg: p.darkCard,
                                    fallbackFg: p.accentSoft,
                                  ),
                                ),
                              ),
                            ),
                            _StaggeredEntrance(
                              delayMs: 40,
                              child: ClipPath(
                                clipper: const ScallopedBadgeClipper(
                                  lobes: 8,
                                  depth: 0.08,
                                ),
                                child: _ArtBox(
                                  url: art0,
                                  size: 186,
                                  fallbackBg: p.darkCard,
                                  fallbackFg: p.accentSoft,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 2,
                              bottom: 14,
                              child: _StaggeredEntrance(
                                delayMs: 200,
                                child: ClipPath(
                                  clipper: const ScallopedBadgeClipper(
                                    lobes: 10,
                                    depth: 0.09,
                                  ),
                                  child: _ArtBox(
                                    url: art2,
                                    size: 92,
                                    fallbackBg: p.darkCard,
                                    fallbackFg: p.accentSoft,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _StaggeredEntrance(
                    delayMs: 220,
                    child: _TiltedTag(
                      text: 'You pressed play.',
                      bg: p.accentSoft,
                      fg: p.darkInk,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _StaggeredEntrance(
                    delayMs: 320,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${widget.year}',
                        style: Theme.of(context).textTheme.displayLarge?.copyWith(
                          fontSize: 96,
                          fontWeight: FontWeight.w900,
                          color: p.accentText,
                          height: 0.95,
                          letterSpacing: -3,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  _StaggeredEntrance(
                    delayMs: 420,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _RoundedPill(
                          text: '${widget.plays} plays',
                          bg: p.pillBg,
                          fg: p.pillText,
                        ),
                        _RoundedPill(
                          text: '${widget.uniqueArtists} artists',
                          bg: p.pillBg,
                          fg: p.pillText,
                        ),
                        _RoundedPill(
                          text: '${widget.uniqueSongs} songs',
                          bg: p.pillBg,
                          fg: p.pillText,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MinutesDialSlide extends StatefulWidget {
  const _MinutesDialSlide({
    required this.palette,
    required this.totalSec,
    required this.plays,
  });

  final _WrappedPalette palette;
  final int totalSec;
  final int plays;

  @override
  State<_MinutesDialSlide> createState() => _MinutesDialSlideState();
}

class _MinutesDialSlideState extends State<_MinutesDialSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dial;

  @override
  void initState() {
    super.initState();
    _dial = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..forward();
  }

  @override
  void dispose() {
    _dial.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final mins = math.max(1, (widget.totalSec / 60).round());
    final formatted = ListeningStatsController.formatDuration(widget.totalSec);

    return Container(
      color: p.darkBg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 72, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 260,
                        height: 260,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            AnimatedBuilder(
                              animation: _dial,
                              builder: (ctx, _) => CustomPaint(
                                size: const Size(260, 260),
                                painter: ClockDialPainter(
                                  progress: Curves.easeOutCubic
                                      .transform(_dial.value),
                                  tickColor: p.pillBg,
                                  highlightColor: p.accentSoft,
                                ),
                              ),
                            ),
                            TweenAnimationBuilder<int>(
                              tween: IntTween(begin: 0, end: mins),
                              duration: const Duration(milliseconds: 1100),
                              curve: Curves.easeOutExpo,
                              builder: (ctx, value, _) => Text(
                                '$value',
                                style: Theme.of(context)
                                    .textTheme
                                    .displayLarge
                                    ?.copyWith(
                                      fontSize: 64,
                                      fontWeight: FontWeight.w900,
                                      color: p.pillBg,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'minutes listened',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: p.accentSoft,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _StaggeredEntrance(
                delayMs: 220,
                child: _TiltedTag(
                  text: 'Time well spent',
                  bg: p.pillBg,
                  fg: p.darkInk,
                ),
              ),
              const SizedBox(height: 14),
              _StaggeredEntrance(
                delayMs: 320,
                child: _RoundedPill(
                  text: formatted,
                  bg: p.accentSoft,
                  fg: p.darkInk,
                ),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  minHeight: 7,
                  value: 1.0,
                  valueColor: AlwaysStoppedAnimation<Color>(p.accentSoft),
                  backgroundColor: p.pillBg.withValues(alpha: 0.25),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Based on ${widget.plays} plays with recorded durations in Octave.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PeakHourSlide extends StatefulWidget {
  const _PeakHourSlide({
    required this.palette,
    required this.hourly,
    required this.peakHour,
    required this.peakPlays,
  });

  final _WrappedPalette palette;
  final List<int> hourly;
  final int peakHour;
  final int peakPlays;

  @override
  State<_PeakHourSlide> createState() => _PeakHourSlideState();
}

class _PeakHourSlideState extends State<_PeakHourSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave;

  @override
  void initState() {
    super.initState();
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat();
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final hourLabel = '${widget.peakHour.toString().padLeft(2, '0')}:00';

    return Container(
      color: p.darkBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _wave,
            builder: (ctx, _) => CustomPaint(
              painter: WavyLinesPainter(
                phase: _wave.value * math.pi * 2,
                lineColor: p.pillBg.withValues(alpha: 0.38),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 74, 22, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Center(
                      child: _StaggeredEntrance(
                        delayMs: 100,
                        child: Container(
                          width: double.infinity,
                          height: 220,
                          decoration: BoxDecoration(
                            color: p.darkCard,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: p.pillBg.withValues(alpha: 0.72),
                              width: 2.5,
                            ),
                          ),
                          child: CustomPaint(
                            painter: HourlyChartPainter(
                              hourlyCounts: widget.hourly,
                              peakHour: widget.peakHour,
                              barColor: p.pillBg.withValues(alpha: 0.35),
                              peakColor: p.pillBg,
                              axisColor: p.pillBg,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _StaggeredEntrance(
                    delayMs: 220,
                    child: _TiltedTag(
                      text: 'Your peak hour',
                      bg: p.pillBg,
                      fg: p.darkInk,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _StaggeredEntrance(
                    delayMs: 320,
                    child: Text(
                      hourLabel,
                      style: Theme.of(context).textTheme.displayLarge?.copyWith(
                        fontSize: 78,
                        fontWeight: FontWeight.w900,
                        color: p.pillBg,
                        height: 1.0,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _StaggeredEntrance(
                    delayMs: 400,
                    child: _RoundedPill(
                      text: '${widget.peakPlays} plays',
                      bg: p.pillBg,
                      fg: p.darkInk,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopSongVinylSlide extends StatefulWidget {
  const _TopSongVinylSlide({
    required this.palette,
    required this.topSongs,
  });

  final _WrappedPalette palette;
  final List<RankedSong> topSongs;

  @override
  State<_TopSongVinylSlide> createState() => _TopSongVinylSlideState();
}

class _TopSongVinylSlideState extends State<_TopSongVinylSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final top = widget.topSongs.first;
    final runners = widget.topSongs.skip(1).take(3).toList();

    return Container(
      color: p.darkBg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 58, 22, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: SizedBox(
                  width: 248,
                  height: 248,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: _spin,
                        builder: (ctx, _) => CustomPaint(
                          size: const Size(242, 242),
                          painter: VinylRecordPainter(
                            rotation: _spin.value * math.pi * 2,
                            discColor: p.pillBg.withValues(alpha: 0.78),
                            grooveColor: p.darkBg.withValues(alpha: 0.25),
                            sheenColor: Colors.white.withValues(alpha: 0.26),
                          ),
                        ),
                      ),
                      ClipPath(
                        clipper: const ScallopedBadgeClipper(
                          lobes: 12,
                          depth: 0.06,
                        ),
                        child: _ArtBox(
                          url: top.song.highResThumb,
                          size: 112,
                          fallbackBg: p.darkCard,
                          fallbackFg: p.accentSoft,
                        ),
                      ),
                      Positioned(
                        right: 4,
                        top: 4,
                        child: _RotatingRankBadge(
                          bg: p.accentSoft,
                          fg: p.darkInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _StaggeredEntrance(
                delayMs: 120,
                child: _TiltedTag(
                  text: 'Your top song',
                  bg: p.accentSoft,
                  fg: p.darkInk,
                ),
              ),
              const SizedBox(height: 8),
              _StaggeredEntrance(
                delayMs: 200,
                child: Text(
                  top.song.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: p.accentText,
                    height: 1.05,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _RoundedPill(
                    text: top.song.artist,
                    bg: p.pillBg,
                    fg: p.pillText,
                  ),
                  _RoundedPill(
                    text: '${top.playCount} ${top.playCount == 1 ? 'time' : 'times'}',
                    bg: p.pillBg,
                    fg: p.pillText,
                  ),
                  _RoundedPill(
                    text: ListeningStatsController.formatDuration(
                      top.totalSeconds,
                    ),
                    bg: p.pillBg,
                    fg: p.pillText,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: runners.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 12,
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                  itemBuilder: (ctx, idx) {
                    final r = runners[idx];
                    return Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${idx + 2}',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: p.pillBg,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: _ArtBox(
                            url: r.song.thumbnailUrl.isNotEmpty
                                ? r.song.thumbnailUrl
                                : r.song.highResThumb,
                            size: 42,
                            fallbackBg: p.darkCard,
                            fallbackFg: p.accentSoft,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              Text(
                                '${r.playCount} ${r.playCount == 1 ? 'time' : 'times'} • ${ListeningStatsController.formatDuration(r.totalSeconds)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Colors.white.withValues(alpha: 0.72),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StreakCalendarSlide extends StatelessWidget {
  const _StreakCalendarSlide({
    required this.palette,
    required this.year,
    required this.activeDays,
    required this.streakDays,
    required this.streakStart,
    required this.streakEnd,
    required this.longestSessionSec,
  });

  final _WrappedPalette palette;
  final int year;
  final Set<DateTime> activeDays;
  final int streakDays;
  final DateTime? streakStart;
  final DateTime? streakEnd;
  final int longestSessionSec;

  String _formatDate(DateTime d) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${weekdays[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final rangeLabel = (streakStart != null && streakEnd != null)
        ? (streakStart == streakEnd
            ? _formatDate(streakStart!)
            : '${_formatDate(streakStart!)} – ${_formatDate(streakEnd!)}')
        : '$year';

    return Container(
      color: p.lightBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: ZigzagLinesPainter(
              phase: 0,
              lineColor: p.darkInk.withValues(alpha: 0.65),
              rows: 11,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 66, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Center(
                      child: Container(
                        width: double.infinity,
                        height: 252,
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: p.darkInk, width: 2.5),
                        ),
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: DotCalendarPainter(
                            year: year,
                            activeDays: activeDays,
                            inactiveColor: p.darkInk.withValues(alpha: 0.16),
                            activeColor: p.darkInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _TiltedTag(
                    text: 'Your longest streak',
                    bg: p.darkInk,
                    fg: p.lightBg,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$streakDays ${streakDays == 1 ? 'day' : 'days'}',
                    style: Theme.of(context).textTheme.displayMedium?.copyWith(
                      fontSize: 56,
                      fontWeight: FontWeight.w900,
                      color: p.darkInk,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _RoundedPill(
                    text: rangeLabel,
                    bg: p.darkInk,
                    fg: p.lightBg,
                  ),
                  const SizedBox(height: 14),
                  _TiltedTag(
                    text: 'Your longest session',
                    bg: p.darkInk,
                    fg: p.lightBg,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    ListeningStatsController.formatDuration(longestSessionSec),
                    style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: p.darkInk,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopArtistRingsSlide extends StatefulWidget {
  const _TopArtistRingsSlide({
    required this.palette,
    required this.topArtists,
  });

  final _WrappedPalette palette;
  final List<RankedArtist> topArtists;

  @override
  State<_TopArtistRingsSlide> createState() => _TopArtistRingsSlideState();
}

class _TopArtistRingsSlideState extends State<_TopArtistRingsSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final top = widget.topArtists.first;
    final runners = widget.topArtists.skip(1).take(3).toList();

    return Container(
      color: p.darkBg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 58, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TiltedTag(
                text: 'Your top artist',
                bg: p.accentSoft,
                fg: p.darkInk,
              ),
              const SizedBox(height: 8),
              Text(
                top.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: p.accentText,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 250,
                width: double.infinity,
                child: ClipRect(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: _pulse,
                        builder: (ctx, _) => CustomPaint(
                          size: const Size(340, 250),
                          painter: ConcentricRingsPainter(
                            ringColor: p.pillBg.withValues(alpha: 0.72),
                            pulse: _pulse.value,
                          ),
                        ),
                      ),
                      ClipPath(
                        clipper: const ScallopedBadgeClipper(
                          lobes: 12,
                          depth: 0.06,
                        ),
                        child: _ArtBox(
                          url: top.thumbnailUrl,
                          size: 164,
                          fallbackBg: p.darkCard,
                          fallbackFg: p.accentSoft,
                          icon: Icons.person_rounded,
                        ),
                      ),
                      Positioned(
                        right: 12,
                        top: 8,
                        child: _RotatingRankBadge(
                          bg: p.accentSoft,
                          fg: p.darkInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _RoundedPill(
                    text: '${top.playCount} ${top.playCount == 1 ? 'time' : 'times'}',
                    bg: p.pillBg,
                    fg: p.pillText,
                  ),
                  _RoundedPill(
                    text: ListeningStatsController.formatDuration(
                      top.totalSeconds,
                    ),
                    bg: p.pillBg,
                    fg: p.pillText,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: runners.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 12,
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                  itemBuilder: (ctx, idx) {
                    final r = runners[idx];
                    return Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${idx + 2}',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: p.pillBg,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                        ClipPath(
                          clipper: const ScallopedBadgeClipper(
                            lobes: 10,
                            depth: 0.08,
                          ),
                          child: _ArtBox(
                            url: r.thumbnailUrl,
                            size: 42,
                            fallbackBg: p.darkCard,
                            fallbackFg: p.accentSoft,
                            icon: Icons.person_rounded,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              Text(
                                '${r.playCount} ${r.playCount == 1 ? 'time' : 'times'} • ${ListeningStatsController.formatDuration(r.totalSeconds)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Colors.white.withValues(alpha: 0.72),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArtistMixSlide extends StatelessWidget {
  const _ArtistMixSlide({
    required this.palette,
    required this.uniqueArtists,
    required this.uniqueSongs,
    required this.plays,
    required this.artworks,
  });

  final _WrappedPalette palette;
  final int uniqueArtists;
  final int uniqueSongs;
  final int plays;
  final List<String> artworks;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final tiles = List<String?>.generate(
      12,
      (i) => artworks.isEmpty ? null : artworks[i % artworks.length],
    );

    return Container(
      color: p.darkBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: ZigzagLinesPainter(
              phase: 0,
              lineColor: p.pillBg.withValues(alpha: 0.36),
              rows: 13,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 68, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Center(
                      child: GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 4,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 10,
                        ),
                        itemCount: tiles.length,
                        itemBuilder: (ctx, i) {
                          return Transform.translate(
                            offset: Offset(0, i.isOdd ? 10 : -4),
                            child: ClipPath(
                              clipper: OrganicBlobClipper(i),
                              child: _ArtBox(
                                url: tiles[i],
                                size: 72,
                                fallbackBg: p.darkCard,
                                fallbackFg: p.accentSoft,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  _TiltedTag(
                    text: 'Your artist mix',
                    bg: p.accentSoft,
                    fg: p.darkInk,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '$uniqueArtists ${uniqueArtists == 1 ? 'artist' : 'artists'}',
                    style: Theme.of(context).textTheme.displayMedium?.copyWith(
                      fontSize: 54,
                      fontWeight: FontWeight.w900,
                      color: p.accentText,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _RoundedPill(
                        text: '$uniqueSongs songs',
                        bg: p.pillBg,
                        fg: p.pillText,
                      ),
                      _RoundedPill(
                        text: '$plays plays',
                        bg: p.pillBg,
                        fg: p.pillText,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BiggestDaySlide extends StatefulWidget {
  const _BiggestDaySlide({
    required this.palette,
    required this.date,
    required this.plays,
  });

  final _WrappedPalette palette;
  final DateTime date;
  final int plays;

  @override
  State<_BiggestDaySlide> createState() => _BiggestDaySlideState();
}

class _BiggestDaySlideState extends State<_BiggestDaySlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rot;

  @override
  void initState() {
    super.initState();
    _rot = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
    )..repeat();
  }

  @override
  void dispose() {
    _rot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    const shortMonths = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const fullMonths = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    const fullDays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    final d = widget.date;

    return Container(
      color: p.darkBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: _rot,
            builder: (ctx, _) => CustomPaint(
              painter: SunburstPainter(
                rotation: _rot.value * math.pi * 2,
                rayColor: p.accentSoft.withValues(alpha: 0.78),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 70, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Center(
                      child: Transform.rotate(
                        angle: -0.07,
                        child: Container(
                          width: 196,
                          height: 204,
                          decoration: BoxDecoration(
                            color: p.darkInk,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: p.accentSoft, width: 3),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                shortMonths[d.month - 1],
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(
                                      color: p.accentSoft,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              Text(
                                '${d.day}',
                                style: Theme.of(context)
                                    .textTheme
                                    .displayLarge
                                    ?.copyWith(
                                      fontSize: 82,
                                      fontWeight: FontWeight.w900,
                                      color: p.accentSoft,
                                      height: 1.0,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  _TiltedTag(
                    text: 'Your biggest day',
                    bg: p.pillBg,
                    fg: p.darkInk,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${fullDays[d.weekday - 1]},\n${fullMonths[d.month - 1]} ${d.day}, ${d.year}',
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: p.pillBg,
                      height: 1.12,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _RoundedPill(
                        text: '${widget.plays} plays',
                        bg: p.accentSoft,
                        fg: p.darkInk,
                      ),
                      _RoundedPill(
                        text: shortDays[d.weekday - 1],
                        bg: p.accentSoft,
                        fg: p.darkInk,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ListeningAgeSlide extends StatefulWidget {
  const _ListeningAgeSlide({
    required this.palette,
    required this.age,
    required this.year,
  });

  final _WrappedPalette palette;
  final int age;
  final int year;

  @override
  State<_ListeningAgeSlide> createState() => _ListeningAgeSlideState();
}

class _ListeningAgeSlideState extends State<_ListeningAgeSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 7),
    )..repeat();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return Container(
      color: p.darkBg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 68, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TiltedTag(
                text: 'Your listening age',
                bg: p.accentSoft,
                fg: p.darkInk,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ClipRect(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: _pulse,
                        builder: (ctx, _) => CustomPaint(
                          size: const Size(380, 340),
                          painter: ConcentricRingsPainter(
                            ringColor: p.pillBg.withValues(alpha: 0.72),
                            pulse: _pulse.value,
                          ),
                        ),
                      ),
                      Container(
                        width: 132,
                        height: 132,
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${widget.age}',
                          style: Theme.of(context)
                              .textTheme
                              .displayLarge
                              ?.copyWith(
                                fontSize: 54,
                                fontWeight: FontWeight.w900,
                                color: p.darkInk,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'You listen like\nyou\'re ${widget.age}',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: p.accentText,
                  height: 1.06,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Your ${widget.year} rotation keeps fresh energy leading the way.',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryStorySlide extends StatelessWidget {
  const _SummaryStorySlide({
    required this.palette,
    required this.year,
    required this.plays,
    required this.totalSec,
    required this.topArtist,
    required this.topSong,
    required this.artworks,
    required this.isSharing,
    required this.onShareIg,
    required this.onShareMore,
  });

  final _WrappedPalette palette;
  final int year;
  final int plays;
  final int totalSec;
  final String topArtist;
  final String topSong;
  final List<String> artworks;
  final bool isSharing;
  final VoidCallback onShareIg;
  final VoidCallback onShareMore;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final art0 = artworks.isNotEmpty ? artworks[0] : null;
    final art1 = artworks.length > 1 ? artworks[1] : art0;
    final art2 = artworks.length > 2 ? artworks[2] : art0;

    return Container(
      color: p.lightBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: WavyLinesPainter(
              phase: 0.4,
              lineColor: p.darkInk.withValues(alpha: 0.55),
              rows: 10,
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 68, 22, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ClipPath(
                            clipper: const OrganicBlobClipper(2),
                            child: _ArtBox(
                              url: art1,
                              size: 94,
                              fallbackBg: p.darkCard,
                              fallbackFg: p.accentSoft,
                            ),
                          ),
                          const SizedBox(width: 8),
                          ClipPath(
                            clipper: const ScallopedBadgeClipper(
                              lobes: 10,
                              depth: 0.08,
                            ),
                            child: _ArtBox(
                              url: art0,
                              size: 112,
                              fallbackBg: p.darkCard,
                              fallbackFg: p.accentSoft,
                            ),
                          ),
                          const SizedBox(width: 8),
                          ClipPath(
                            clipper: const OrganicBlobClipper(1),
                            child: _ArtBox(
                              url: art2,
                              size: 94,
                              fallbackBg: p.darkCard,
                              fallbackFg: p.accentSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _TiltedTag(
                    text: 'Your year in music',
                    bg: p.darkInk,
                    fg: p.lightBg,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Your $year Wrapped',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: p.darkInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$plays',
                    style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      fontSize: 64,
                      fontWeight: FontWeight.w900,
                      color: p.darkInk,
                      height: 1.0,
                    ),
                  ),
                  Text(
                    'Plays',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: p.darkInk,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _RoundedPill(
                        text: ListeningStatsController.formatDuration(totalSec),
                        bg: p.darkInk,
                        fg: p.lightBg,
                      ),
                      _RoundedPill(
                        text: topArtist,
                        bg: p.darkInk,
                        fg: p.lightBg,
                      ),
                      _RoundedPill(
                        text: topSong,
                        bg: p.darkInk,
                        fg: p.lightBg,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Visibility(
                    visible: !isSharing,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: p.darkInk,
                              foregroundColor: p.lightBg,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: isSharing ? null : onShareIg,
                            icon: isSharing
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: p.lightBg,
                                    ),
                                  )
                                : const Icon(Icons.auto_awesome_rounded,
                                    size: 18),
                            label: const Text(
                              'Share to IG Story',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: p.darkInk,
                            foregroundColor: p.lightBg,
                            fixedSize: const Size(52, 52),
                          ),
                          tooltip: 'Share summary',
                          onPressed: isSharing ? null : onShareMore,
                          icon: const Icon(Icons.share_rounded),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
