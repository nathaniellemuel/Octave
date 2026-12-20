import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../../core/lyrics/lyrics_service.dart';
import '../../core/models/music_models.dart';
import '../../core/theme/artwork_color_controller.dart';
import '../widgets/octave_logo.dart';
import '../widgets/song_artwork.dart';

enum ShareCardMode { song, lyrics }

enum _CardStyle { solid, blurredArt, gradient, minimal, poster, linerNotes }

String _cardStyleLabel(_CardStyle style) => switch (style) {
      _CardStyle.solid => 'Solid',
      _CardStyle.blurredArt => 'Blur',
      _CardStyle.gradient => 'Gradient',
      _CardStyle.minimal => 'Minimal',
      _CardStyle.poster => 'Poster',
      _CardStyle.linerNotes => 'Liner Notes',
    };

String shareCardCatalogCode(String seed) {
  var hash = 0x811C9DC5;
  final input = seed.isEmpty ? 'OCTAVE' : seed;
  for (var i = 0; i < input.length; i++) {
    hash ^= input.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return (hash & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0');
}

enum _FontStyle { boldSans, editorial, compact }

class SelectLyricsPage extends StatefulWidget {
  const SelectLyricsPage({
    super.key,
    required this.song,
    required this.lines,
    this.initialIndex,
  });

  final Song song;
  final List<LyricLine> lines;
  final int? initialIndex;

  @override
  State<SelectLyricsPage> createState() => _SelectLyricsPageState();
}

class _SelectLyricsPageState extends State<SelectLyricsPage> {
  static const _maxLines = 5;
  final Set<int> _selected = {};

  @override
  void initState() {
    super.initState();
    final start = widget.initialIndex;
    if (start != null && start >= 0 && start < widget.lines.length) {
      _selected.add(start);
    } else if (widget.lines.isNotEmpty) {
      _selected.add(0);
    }
  }

  void _toggleLine(int idx) {
    setState(() {
      if (_selected.contains(idx)) {
        if (_selected.length > 1) _selected.remove(idx);
      } else if (_selected.length < _maxLines) {
        _selected.add(idx);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You can select up to 5 lines')),
        );
      }
    });
  }

  List<String> get _selectedTexts {
    final sorted = _selected.toList()..sort();
    return sorted.map((i) => widget.lines[i].text).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
          onPressed: () => Navigator.of(context).pop(),
        ),
        centerTitle: true,
        title: Column(
          children: [
            const Text('Select Lyrics', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(
              '${_selected.length} ${_selected.length == 1 ? 'line' : 'lines'} selected',
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: widget.lines.length,
              itemBuilder: (ctx, i) {
                final line = widget.lines[i];
                final isSel = _selected.contains(i);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: isSel
                        ? cs.primaryContainer
                        : cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => _toggleLine(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                line.text,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight:
                                      isSel ? FontWeight.w700 : FontWeight.w500,
                                  color: isSel
                                      ? cs.onPrimaryContainer
                                      : cs.onSurface.withValues(alpha: 0.78),
                                ),
                              ),
                            ),
                            if (isSel) ...[
                              const SizedBox(width: 10),
                              Icon(
                                Icons.check_circle_rounded,
                                color: cs.primary,
                                size: 22,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _selected.isEmpty
                      ? null
                      : () {
                          final picked = _selectedTexts;
                          Navigator.of(context).pop(picked);
                        },
                  child: const Text(
                    'Continue',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showShareStudio(
  BuildContext context, {
  required Song song,
  List<LyricLine>? allLyrics,
  List<String>? initialSelectedLyrics,
  ShareCardMode initialMode = ShareCardMode.song,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    showDragHandle: true,
    backgroundColor: const Color(0xFF141416),
    builder: (ctx) => ShareStudioSheet(
      song: song,
      allLyrics: allLyrics,
      initialSelectedLyrics: initialSelectedLyrics,
      initialMode: initialMode,
    ),
  );
}

class ShareStudioSheet extends StatefulWidget {
  const ShareStudioSheet({
    super.key,
    required this.song,
    this.allLyrics,
    this.initialSelectedLyrics,
    this.initialMode = ShareCardMode.song,
  });

  final Song song;
  final List<LyricLine>? allLyrics;
  final List<String>? initialSelectedLyrics;
  final ShareCardMode initialMode;

  @override
  State<ShareStudioSheet> createState() => _ShareStudioSheetState();
}

class _ShareStudioSheetState extends State<ShareStudioSheet> {
  static const _shareChannel = MethodChannel('octave/share');
  static const _powerChannel = MethodChannel('octave/power');

  final GlobalKey _captureKey = GlobalKey();
  late ShareCardMode _mode;
  late List<String> _selectedLyrics;
  List<Color> _swatches = ArtworkColorController.defaultSwatches;
  int _colorIndex = 0;
  _CardStyle _cardStyle = _CardStyle.solid;
  _FontStyle _fontStyle = _FontStyle.boldSans;
  TextAlign _textAlign = TextAlign.left;
  bool _songBlurBackdrop = true;
  bool _busy = false;
  String? _toastMessage;
  bool _toastError = false;
  Timer? _toastTimer;

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }

  void _showToast(String message, {bool isError = false}) {
    _toastTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _toastMessage = message;
      _toastError = isError;
    });
    _toastTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) {
        setState(() => _toastMessage = null);
      }
    });
  }

  bool get _hasLyrics =>
      (widget.allLyrics != null && widget.allLyrics!.isNotEmpty) ||
      _selectedLyrics.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _selectedLyrics = List<String>.from(widget.initialSelectedLyrics ?? const []);
    if (_selectedLyrics.isEmpty &&
        widget.allLyrics != null &&
        widget.allLyrics!.isNotEmpty) {
      _selectedLyrics = widget.allLyrics!.take(3).map((l) => l.text).toList();
    }
    _mode = widget.initialMode == ShareCardMode.lyrics && _hasLyrics
        ? ShareCardMode.lyrics
        : ShareCardMode.song;
    unawaited(_loadPalette());
  }

  Future<void> _loadPalette() async {
    final url = widget.song.highResThumb.isNotEmpty
        ? widget.song.highResThumb
        : widget.song.thumbnailUrl;
    final ctrl = context.read<ArtworkColorController>();
    final palette = await ctrl.extractPalette(url);
    if (!mounted) return;
    setState(() => _swatches = palette);
  }

  Color get _activeColor =>
      _swatches[_colorIndex.clamp(0, _swatches.length - 1)];

  String _toHex(Color color) {
    final argb = color.toARGB32();
    final rgb = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return '#$rgb';
  }

  Future<String?> _captureCardPng() async {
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
    final kind = _mode == ShareCardMode.lyrics ? 'lyrics' : 'song';
    final file = File(
      '${sharedDir.path}/octave_${kind}_${widget.song.videoId}.png',
    );
    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
    return file.path;
  }

  Future<void> _editLyrics() async {
    final lines = widget.allLyrics;
    if (lines == null || lines.isEmpty) return;
    final picked = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute<List<String>>(
        builder: (_) => SelectLyricsPage(song: widget.song, lines: lines),
      ),
    );
    if (picked != null && picked.isNotEmpty && mounted) {
      setState(() {
        _selectedLyrics = picked;
        _mode = ShareCardMode.lyrics;
      });
    }
  }

  Future<void> _openCustomizer() async {
    final updated = await Navigator.of(context).push<_CardCustomizeResult>(
      MaterialPageRoute<_CardCustomizeResult>(
        builder: (_) => _CustomizeShareCardPage(
          song: widget.song,
          mode: _mode,
          lyrics: _selectedLyrics,
          swatches: _swatches,
          initialColorIndex: _colorIndex,
          initialStyle: _cardStyle,
          initialFont: _fontStyle,
          initialAlign: _textAlign,
          initialSongBlur: _songBlurBackdrop,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _colorIndex = updated.colorIndex;
        _cardStyle = updated.style;
        _fontStyle = updated.font;
        _textAlign = updated.align;
        _songBlurBackdrop = updated.songBlur;
      });
    }
  }

  Future<void> _copyLink() async {
    final url = 'https://music.youtube.com/watch?v=${widget.song.videoId}';
    await Clipboard.setData(ClipboardData(text: url));
    unawaited(
      _powerChannel.invokeMethod<bool>('vibrateTick').catchError((_) => false),
    );
    _showToast('Song link copied to clipboard');
  }

  Future<void> _shareAction(String target) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final path = await _captureCardPng();
      if (path == null) return;
      final songLink =
          '${widget.song.title} — ${widget.song.artist}\nhttps://music.youtube.com/watch?v=${widget.song.videoId}';

      if (target == 'ig') {
        final isLinerNotes =
            _mode == ShareCardMode.lyrics && _cardStyle == _CardStyle.linerNotes;
        final topBg = isLinerNotes
            ? const Color(0xFF2E2922)
            : Color.alphaBlend(
                _activeColor.withValues(alpha: 0.85),
                const Color(0xFF1E1E24),
              );
        final bottomBg = isLinerNotes
            ? const Color(0xFF12100D)
            : Color.alphaBlend(
                _activeColor.withValues(alpha: 0.35),
                const Color(0xFF0A0A0E),
              );
        await _shareChannel.invokeMethod<String>('shareToInstagramStory', {
          'imagePath': path,
          'topColor': _toHex(topBg),
          'bottomColor': _toHex(bottomBg),
          'asSticker': true,
        });
      } else if (target == 'whatsapp') {
        await _shareChannel.invokeMethod<String>('shareToPackage', {
          'imagePath': path,
          'packageName': 'com.whatsapp',
          'text': songLink,
        });
      } else if (target == 'save') {
        await _shareChannel.invokeMethod<bool>('saveImageToGallery', {
          'imagePath': path,
          'fileName':
              'octave_${_mode.name}_${DateTime.now().millisecondsSinceEpoch}.png',
        });
        unawaited(
          _powerChannel
              .invokeMethod<bool>('vibrateTick')
              .catchError((_) => false),
        );
        _showToast('Image saved to Pictures/Octave');
      } else {
        await _shareChannel.invokeMethod<bool>('shareImage', {
          'imagePath': path,
          'text': songLink,
        });
      }
    } catch (e) {
      _showToast('Share failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.88;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
              RepaintBoundary(
                key: _captureKey,
                child: ColoredBox(
                  color: Colors.transparent,
                  child: _mode == ShareCardMode.lyrics
                      ? _LyricsShareCard(
                          song: widget.song,
                          lines: _selectedLyrics,
                          baseColor: _activeColor,
                          style: _cardStyle,
                          fontStyle: _fontStyle,
                          textAlign: _textAlign,
                        )
                      : _SongShareCard(
                          song: widget.song,
                          baseColor: _activeColor,
                          useBlurredArtwork: _songBlurBackdrop,
                          fontStyle: _fontStyle,
                          textAlign: _textAlign,
                        ),
                ),
              ),
              const SizedBox(height: 18),
              if (_hasLyrics)
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF26262A),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ModeTab(
                          label: 'Song',
                          selected: _mode == ShareCardMode.song,
                          onTap: () =>
                              setState(() => _mode = ShareCardMode.song),
                        ),
                      ),
                      Expanded(
                        child: _ModeTab(
                          label: 'Lyrics',
                          selected: _mode == ShareCardMode.lyrics,
                          onTap: () =>
                              setState(() => _mode = ShareCardMode.lyrics),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              if (_mode == ShareCardMode.lyrics)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.allLyrics != null &&
                        widget.allLyrics!.isNotEmpty) ...[
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF26262A),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: _editLyrics,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit lyrics'),
                      ),
                      const SizedBox(width: 10),
                    ],
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF26262A),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _openCustomizer,
                      icon: const Icon(Icons.palette_outlined, size: 18),
                      label: const Text('Customize'),
                    ),
                  ],
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _QuickSwatchCircle(
                      selected: _songBlurBackdrop,
                      onTap: () => setState(() => _songBlurBackdrop = true),
                      child: ClipOval(
                        child: SongArtwork.fromSong(
                          widget.song,
                          width: 34,
                          height: 34,
                          placeholderIconSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    for (int i = 0; i < 3 && i < _swatches.length; i++) ...[
                      _QuickSwatchCircle(
                        selected: !_songBlurBackdrop && _colorIndex == i,
                        onTap: () => setState(() {
                          _songBlurBackdrop = false;
                          _colorIndex = i;
                        }),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: _swatches[i],
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    _QuickSwatchCircle(
                      selected: false,
                      onTap: _openCustomizer,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: const BoxDecoration(
                          color: Color(0xFF26262A),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.tune_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ShareTargetButton(
                    icon: Icons.link_rounded,
                    label: 'Copy link',
                    bg: const Color(0xFF2B2B30),
                    onTap: _busy ? null : _copyLink,
                  ),
                  _ShareTargetButton(
                    icon: Icons.auto_awesome_rounded,
                    label: 'Stories',
                    gradient: const LinearGradient(
                      begin: Alignment.bottomLeft,
                      end: Alignment.topRight,
                      colors: [
                        Color(0xFFFEDA75),
                        Color(0xFFFA7E1E),
                        Color(0xFFD62976),
                        Color(0xFF962FBF),
                      ],
                    ),
                    onTap: _busy ? null : () => _shareAction('ig'),
                  ),
                  _ShareTargetButton(
                    icon: Icons.chat_rounded,
                    label: 'WhatsApp',
                    bg: const Color(0xFF25D366),
                    onTap: _busy ? null : () => _shareAction('whatsapp'),
                  ),
                  _ShareTargetButton(
                    icon: Icons.download_rounded,
                    label: 'Save',
                    bg: const Color(0xFF2B2B30),
                    onTap: _busy ? null : () => _shareAction('save'),
                  ),
                  _ShareTargetButton(
                    icon: Icons.more_horiz_rounded,
                    label: 'More',
                    bg: const Color(0xFF2B2B30),
                    onTap: _busy ? null : () => _shareAction('more'),
                  ),
                ],
              ),
            ],
          ),
        ),
            if (_toastMessage != null)
              Positioned(
                left: 20,
                right: 20,
                top: 8,
                child: IgnorePointer(
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Container(
                        key: ValueKey(_toastMessage),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _toastError
                              ? const Color(0xFF5A1E1E)
                              : const Color(0xFF1D3B2A),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _toastError
                                ? const Color(0xFFE57373)
                                : const Color(0xFF66BB6A),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _toastError
                                  ? Icons.error_outline_rounded
                                  : Icons.check_circle_rounded,
                              color: _toastError
                                  ? const Color(0xFFEF9A9A)
                                  : const Color(0xFF81C784),
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _toastMessage!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : Colors.white70,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}

class _QuickSwatchCircle extends StatelessWidget {
  const _QuickSwatchCircle({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? Colors.white : Colors.white24,
            width: selected ? 2.2 : 1,
          ),
        ),
        child: child,
      ),
    );
  }
}

class _ShareTargetButton extends StatelessWidget {
  const _ShareTargetButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.bg,
    this.gradient,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? bg;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: gradient == null ? bg : null,
              gradient: gradient,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _LyricsShareCard extends StatelessWidget {
  const _LyricsShareCard({
    required this.song,
    required this.lines,
    required this.baseColor,
    required this.style,
    required this.fontStyle,
    required this.textAlign,
  });

  final Song song;
  final List<String> lines;
  final Color baseColor;
  final _CardStyle style;
  final _FontStyle fontStyle;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    if (style == _CardStyle.poster) {
      return _PosterLyricsCard(
        song: song,
        lines: lines,
        baseColor: baseColor,
        fontStyle: fontStyle,
        textAlign: textAlign,
      );
    }
    if (style == _CardStyle.linerNotes) {
      return _LinerNotesLyricsCard(
        song: song,
        lines: lines,
        baseColor: baseColor,
        fontStyle: fontStyle,
        textAlign: textAlign,
      );
    }

    final isLight = baseColor.computeLuminance() > 0.55 &&
        style != _CardStyle.blurredArt;
    final fg = isLight ? const Color(0xFF161618) : Colors.white;
    final mutedFg = fg.withValues(alpha: 0.78);

    final artUrl =
        song.highResThumb.isNotEmpty ? song.highResThumb : song.thumbnailUrl;

    final lyricTextStyle = switch (fontStyle) {
      _FontStyle.boldSans => TextStyle(
          color: fg,
          fontSize: lines.length <= 2 ? 25 : 21,
          fontWeight: FontWeight.w800,
          height: 1.24,
          letterSpacing: -0.4,
        ),
      _FontStyle.editorial => TextStyle(
          color: fg,
          fontSize: lines.length <= 2 ? 25 : 21,
          fontWeight: FontWeight.w700,
          fontStyle: FontStyle.italic,
          height: 1.28,
        ),
      _FontStyle.compact => TextStyle(
          color: fg,
          fontSize: lines.length <= 2 ? 22 : 18,
          fontWeight: FontWeight.w700,
          height: 1.32,
          letterSpacing: 0.4,
        ),
    };

    return ClipRRect(
      clipBehavior: Clip.antiAliasWithSaveLayer,
      borderRadius: BorderRadius.circular(22),
      child: Stack(
        children: [
          Positioned.fill(
            child: style == _CardStyle.blurredArt && artUrl.isNotEmpty
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: 24,
                          sigmaY: 24,
                          tileMode: TileMode.clamp,
                        ),
                        child: SongArtwork.fromSong(
                          song,
                          fit: BoxFit.cover,
                          placeholderIconSize: 48,
                        ),
                      ),
                      ColoredBox(
                        color: Colors.black.withValues(alpha: 0.42),
                      ),
                    ],
                  )
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: style == _CardStyle.minimal
                          ? const Color(0xFF1A1A1E)
                          : baseColor,
                      gradient: style == _CardStyle.gradient
                          ? LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                baseColor,
                                Color.alphaBlend(
                                  Colors.black.withValues(alpha: 0.35),
                                  baseColor,
                                ),
                              ],
                            )
                          : null,
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SongArtwork.fromSong(
                        song,
                        width: 40,
                        height: 40,
                        placeholderIconSize: 20,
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
                            style: TextStyle(
                              color: fg,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            'Song • ${song.artist}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: mutedFg,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  lines.join('\n'),
                  textAlign: textAlign,
                  style: lyricTextStyle,
                ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    const OctaveLogo(size: 20),
                    const SizedBox(width: 7),
                    Text(
                      'Octave',
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PosterLyricsCard extends StatelessWidget {
  const _PosterLyricsCard({
    required this.song,
    required this.lines,
    required this.baseColor,
    required this.fontStyle,
    required this.textAlign,
  });

  final Song song;
  final List<String> lines;
  final Color baseColor;
  final _FontStyle fontStyle;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final code = shareCardCatalogCode(
      song.videoId.isNotEmpty ? song.videoId : song.title,
    );
    final bannerColor =
        Color.lerp(baseColor, const Color(0xFFF6E3A0), 0.58) ??
            const Color(0xFFF6E3A0);
    final bannerFg = bannerColor.computeLuminance() > 0.45
        ? const Color(0xFF161513)
        : Colors.white;
    final darkPanel = Color.alphaBlend(
      baseColor.withValues(alpha: 0.34),
      const Color(0xFF1A1918),
    );
    final frameBorder = Color.lerp(bannerColor, Colors.white, 0.35) ??
        const Color(0xFFF3EAD8);

    final quoteStyle = switch (fontStyle) {
      _FontStyle.boldSans => TextStyle(
          color: Colors.white,
          fontSize: lines.length <= 2 ? 13 : 11.5,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
      _FontStyle.editorial => TextStyle(
          color: Colors.white,
          fontSize: lines.length <= 2 ? 13 : 11.5,
          fontWeight: FontWeight.w600,
          fontStyle: FontStyle.italic,
          height: 1.32,
        ),
      _FontStyle.compact => TextStyle(
          color: Colors.white,
          fontSize: lines.length <= 2 ? 12 : 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.35,
          height: 1.32,
        ),
    };

    return ClipRRect(
      clipBehavior: Clip.antiAliasWithSaveLayer,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        color: darkPanel,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 26,
              color: bannerColor,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'NOW PLAYING  ✦  OCTAVE  ✦  2026  ✦  NOW PLAYING',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: TextStyle(
                  color: bannerFg,
                  fontSize: 9.2,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.3,
                ),
              ),
            ),
            AspectRatio(
              aspectRatio: 1.08,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SongArtwork.fromSong(
                    song,
                    fit: BoxFit.cover,
                    placeholderIconSize: 56,
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.55, 0.86, 1.0],
                        colors: [
                          Colors.transparent,
                          darkPanel.withValues(alpha: 0.72),
                          darkPanel,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    song.artist.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.82),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2.0,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Divider(
                    height: 1,
                    thickness: 0.8,
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    song.title.toUpperCase(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      height: 1.08,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Transform.rotate(
                          angle: -0.025,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.30),
                              border: Border.all(
                                color: frameBorder,
                                width: 1.4,
                              ),
                            ),
                            child: Text(
                              lines.join('\n'),
                              textAlign: textAlign,
                              style: quoteStyle,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'NO. $code',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.62),
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.9,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OctaveLogo(size: 16),
                              SizedBox(width: 5),
                              Text(
                                'Octave',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinerNotesLyricsCard extends StatelessWidget {
  const _LinerNotesLyricsCard({
    required this.song,
    required this.lines,
    required this.baseColor,
    required this.fontStyle,
    required this.textAlign,
  });

  final Song song;
  final List<String> lines;
  final Color baseColor;
  final _FontStyle fontStyle;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final code = shareCardCatalogCode(
      song.videoId.isNotEmpty ? song.videoId : song.title,
    );
    const paperLight = Color(0xFFF6F1E4);
    const paperEdge = Color(0xFFEBE2CC);
    const ink = Color(0xFF1D1B18);
    const mutedInk = Color(0xFF7B7364);
    final quoteTint = Color.lerp(baseColor, const Color(0xFF78683E), 0.65) ??
        const Color(0xFF78683E);

    final lyricStyle = switch (fontStyle) {
      _FontStyle.boldSans => TextStyle(
          color: ink,
          fontFamily: 'serif',
          fontSize: lines.length <= 2 ? 23 : 19,
          fontWeight: FontWeight.w600,
          height: 1.28,
        ),
      _FontStyle.editorial => TextStyle(
          color: ink,
          fontFamily: 'serif',
          fontSize: lines.length <= 2 ? 23 : 19,
          fontWeight: FontWeight.w500,
          fontStyle: FontStyle.italic,
          height: 1.3,
        ),
      _FontStyle.compact => TextStyle(
          color: ink,
          fontFamily: 'serif',
          fontSize: lines.length <= 2 ? 20 : 16.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.25,
          height: 1.32,
        ),
    };

    final album = song.album?.trim() ?? '';
    final duration = song.durationLabel;

    return ClipRRect(
      clipBehavior: Clip.antiAliasWithSaveLayer,
      borderRadius: BorderRadius.circular(22),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.15),
            radius: 1.05,
            colors: [
              Color.alphaBlend(baseColor.withValues(alpha: 0.04), paperLight),
              paperEdge,
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'LINER NOTES',
                          style: TextStyle(
                            color: mutedInk,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'No. $code',
                          style: TextStyle(
                            color: mutedInk.withValues(alpha: 0.85),
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          '\u201C',
                          style: TextStyle(
                            color: quoteTint,
                            fontFamily: 'serif',
                            fontSize: 48,
                            fontWeight: FontWeight.w900,
                            height: 0.72,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.topCenter,
                    children: [
                      Transform.rotate(
                        angle: 0.06,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(5, 5, 5, 11),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.16),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: SongArtwork.fromSong(
                            song,
                            width: 82,
                            height: 82,
                            placeholderIconSize: 28,
                          ),
                        ),
                      ),
                      Positioned(
                        top: -5,
                        child: Transform.rotate(
                          angle: -0.04,
                          child: Container(
                            width: 38,
                            height: 11,
                            color: const Color(0xFFE4DAC2).withValues(alpha: 0.88),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                lines.join('\n'),
                textAlign: textAlign,
                style: lyricStyle,
              ),
              const SizedBox(height: 22),
              _DottedLedgerRow(label: 'TITLE', value: song.title),
              const SizedBox(height: 4),
              _DottedLedgerRow(label: 'ARTIST', value: song.artist),
              if (album.isNotEmpty) ...[
                const SizedBox(height: 4),
                _DottedLedgerRow(label: 'ALBUM', value: album),
              ],
              if (duration.isNotEmpty) ...[
                const SizedBox(height: 4),
                _DottedLedgerRow(label: 'LENGTH', value: duration),
              ],
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 114,
                        height: 24,
                        child: CustomPaint(
                          painter: _BarcodePainter(
                            seed: song.videoId.isNotEmpty
                                ? song.videoId
                                : song.title,
                            color: ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'OC-$code',
                        style: const TextStyle(
                          color: mutedInk,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.9,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OctaveLogo(size: 18),
                      SizedBox(width: 6),
                      Text(
                        'Octave',
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DottedLedgerRow extends StatelessWidget {
  const _DottedLedgerRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF8A8172),
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: 8,
            child: CustomPaint(
              painter: const _DottedLinePainter(color: Color(0xFFBDB4A1)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 165),
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: Color(0xFF1D1B18),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _DottedLinePainter extends CustomPainter {
  const _DottedLinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final y = size.height - 1.5;
    for (double x = 0; x < size.width; x += 4.2) {
      canvas.drawCircle(Offset(x, y), 0.75, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DottedLinePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _BarcodePainter extends CustomPainter {
  const _BarcodePainter({
    required this.seed,
    required this.color,
  });

  final String seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    var state = 0x9E3779B9;
    final src = seed.isEmpty ? 'OCTAVE' : seed;
    for (var i = 0; i < src.length; i++) {
      state = ((state ^ src.codeUnitAt(i)) * 0x45D9F3B) & 0xFFFFFFFF;
    }

    double x = 0;
    var index = 0;
    while (x < size.width - 1.5) {
      state = (state * 1664525 + 1013904223) & 0xFFFFFFFF;
      final isEdge = index < 2 || x > size.width - 6;
      final barWidth = isEdge
          ? 1.5
          : ((state & 0x3) == 0
              ? 2.8
              : ((state & 0x1) == 0 ? 1.8 : 1.0));
      final gap = isEdge ? 1.4 : (((state >> 4) & 0x3) == 0 ? 2.4 : 1.3);
      if (x + barWidth <= size.width) {
        canvas.drawRect(Rect.fromLTWH(x, 0, barWidth, size.height), paint);
      }
      x += barWidth + gap;
      index++;
    }
  }

  @override
  bool shouldRepaint(covariant _BarcodePainter oldDelegate) =>
      oldDelegate.seed != seed || oldDelegate.color != color;
}

class _SongShareCard extends StatelessWidget {
  const _SongShareCard({
    required this.song,
    required this.baseColor,
    required this.useBlurredArtwork,
    this.fontStyle = _FontStyle.boldSans,
    this.textAlign = TextAlign.left,
  });

  final Song song;
  final Color baseColor;
  final bool useBlurredArtwork;
  final _FontStyle fontStyle;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final artUrl =
        song.highResThumb.isNotEmpty ? song.highResThumb : song.thumbnailUrl;
    final alignCross = textAlign == TextAlign.center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;
    final alignMain = textAlign == TextAlign.center
        ? MainAxisAlignment.center
        : MainAxisAlignment.start;

    final titleStyle = switch (fontStyle) {
      _FontStyle.boldSans => const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 16,
          letterSpacing: -0.2,
        ),
      _FontStyle.editorial => const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontStyle: FontStyle.italic,
          fontSize: 16,
        ),
      _FontStyle.compact => const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 14,
          letterSpacing: 0.6,
        ),
    };

    final innerCard = Container(
      width: 236,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          baseColor.withValues(alpha: 0.22),
          const Color(0xFF141418),
        ).withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: alignCross,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SongArtwork.fromSong(
              song,
              width: 208,
              height: 208,
              placeholderIconSize: 48,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            song.title,
            textAlign: textAlign,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: titleStyle,
          ),
          const SizedBox(height: 2),
          Text(
            song.artist,
            textAlign: textAlign,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: alignMain,
            children: const [
              OctaveLogo(size: 16),
              SizedBox(width: 6),
              Text(
                'Octave',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (!useBlurredArtwork) {
      return innerCard;
    }

    return ClipRRect(
      clipBehavior: Clip.antiAliasWithSaveLayer,
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        width: 270,
        height: 480,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (artUrl.isNotEmpty) ...[
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(
                  sigmaX: 22,
                  sigmaY: 22,
                  tileMode: TileMode.clamp,
                ),
                child: SongArtwork.fromSong(
                  song,
                  fit: BoxFit.cover,
                  placeholderIconSize: 48,
                ),
              ),
              ColoredBox(
                color: Colors.black.withValues(alpha: 0.34),
              ),
            ] else
              Container(color: baseColor),
            Center(child: innerCard),
          ],
        ),
      ),
    );
  }
}

class _CardCustomizeResult {
  const _CardCustomizeResult({
    required this.colorIndex,
    required this.style,
    required this.font,
    required this.align,
    required this.songBlur,
  });

  final int colorIndex;
  final _CardStyle style;
  final _FontStyle font;
  final TextAlign align;
  final bool songBlur;
}

class _CustomizeShareCardPage extends StatefulWidget {
  const _CustomizeShareCardPage({
    required this.song,
    required this.mode,
    required this.lyrics,
    required this.swatches,
    required this.initialColorIndex,
    required this.initialStyle,
    required this.initialFont,
    required this.initialAlign,
    required this.initialSongBlur,
  });

  final Song song;
  final ShareCardMode mode;
  final List<String> lyrics;
  final List<Color> swatches;
  final int initialColorIndex;
  final _CardStyle initialStyle;
  final _FontStyle initialFont;
  final TextAlign initialAlign;
  final bool initialSongBlur;

  @override
  State<_CustomizeShareCardPage> createState() =>
      _CustomizeShareCardPageState();
}

class _CustomizeShareCardPageState extends State<_CustomizeShareCardPage> {
  late int _colorIndex;
  late _CardStyle _style;
  late _FontStyle _font;
  late TextAlign _align;
  late bool _songBlur;

  @override
  void initState() {
    super.initState();
    _colorIndex = widget.initialColorIndex;
    _style = widget.initialStyle;
    _font = widget.initialFont;
    _align = widget.initialAlign;
    _songBlur = widget.initialSongBlur;
  }

  Color get _activeColor =>
      widget.swatches[_colorIndex.clamp(0, widget.swatches.length - 1)];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color.alphaBlend(
        _activeColor.withValues(alpha: 0.25),
        const Color(0xFF0D0F10),
      ),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: widget.mode == ShareCardMode.lyrics
                        ? _LyricsShareCard(
                            song: widget.song,
                            lines: widget.lyrics,
                            baseColor: _activeColor,
                            style: _style,
                            fontStyle: _font,
                            textAlign: _align,
                          )
                        : _SongShareCard(
                            song: widget.song,
                            baseColor: _activeColor,
                            useBlurredArtwork: _songBlur,
                            fontStyle: _font,
                            textAlign: _align,
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              if (widget.mode == ShareCardMode.lyrics) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Style: ${_cardStyleLabel(_style)}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _EditorToolTile(
                    label: 'color',
                    iconWidget: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: _activeColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white70, width: 1.5),
                      ),
                    ),
                    onTap: () => setState(() {
                      _songBlur = false;
                      _colorIndex = (_colorIndex + 1) % widget.swatches.length;
                    }),
                  ),
                  const SizedBox(width: 10),
                  _EditorToolTile(
                    label: 'style',
                    iconWidget: const Icon(
                      Icons.image_outlined,
                      color: Colors.white,
                      size: 24,
                    ),
                    onTap: () => setState(() {
                      if (widget.mode == ShareCardMode.song) {
                        _songBlur = !_songBlur;
                      } else {
                        const styles = _CardStyle.values;
                        _style = styles[(styles.indexOf(_style) + 1) %
                            styles.length];
                      }
                    }),
                  ),
                  const SizedBox(width: 10),
                  _EditorToolTile(
                    label: 'text',
                    iconWidget: const Icon(
                      Icons.text_fields_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                    onTap: () => setState(() {
                      const fonts = _FontStyle.values;
                      _font = fonts[(fonts.indexOf(_font) + 1) % fonts.length];
                    }),
                  ),
                  const SizedBox(width: 10),
                  _EditorToolTile(
                    label: 'align',
                    iconWidget: Icon(
                      _align == TextAlign.center
                          ? Icons.format_align_center_rounded
                          : Icons.format_align_left_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                    onTap: () => setState(() {
                      _align = _align == TextAlign.left
                          ? TextAlign.center
                          : TextAlign.left;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 34,
                    vertical: 14,
                  ),
                  shape: const StadiumBorder(),
                ),
                onPressed: () {
                  Navigator.of(context).pop(
                    _CardCustomizeResult(
                      colorIndex: _colorIndex,
                      style: _style,
                      font: _font,
                      align: _align,
                      songBlur: _songBlur,
                    ),
                  );
                },
                child: const Text(
                  'Done',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditorToolTile extends StatelessWidget {
  const _EditorToolTile({
    required this.label,
    required this.iconWidget,
    required this.onTap,
  });

  final String label;
  final Widget iconWidget;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1C2124),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 68,
          height: 68,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              iconWidget,
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
