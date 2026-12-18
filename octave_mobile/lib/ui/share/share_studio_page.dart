import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../../core/lyrics/lyrics_service.dart';
import '../../core/models/music_models.dart';
import '../../core/theme/artwork_color_controller.dart';
import '../widgets/octave_logo.dart';

enum ShareCardMode { song, lyrics }

enum _CardStyle { solid, blurredArt, gradient, minimal }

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
        final useSticker = _mode == ShareCardMode.lyrics
            ? _cardStyle != _CardStyle.blurredArt
            : !_songBlurBackdrop;
        final topBg = Color.alphaBlend(
          _activeColor.withValues(alpha: 0.78),
          const Color(0xFF1A1A1E),
        );
        final bottomBg = Color.alphaBlend(
          _activeColor.withValues(alpha: 0.45),
          const Color(0xFF0A0A0C),
        );
        await _shareChannel.invokeMethod<String>('shareToInstagramStory', {
          'imagePath': path,
          'topColor': _toHex(topBg),
          'bottomColor': _toHex(bottomBg),
          'asSticker': useSticker,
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
                        child: CachedNetworkImage(
                          imageUrl: widget.song.thumbnailUrl.isNotEmpty
                              ? widget.song.thumbnailUrl
                              : widget.song.highResThumb,
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                          errorWidget: (c, u, e) =>
                              const Icon(Icons.music_note_rounded, size: 16),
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
      borderRadius: BorderRadius.circular(22),
      child: Stack(
        children: [
          Positioned.fill(
            child: style == _CardStyle.blurredArt && artUrl.isNotEmpty
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: artUrl,
                        fit: BoxFit.cover,
                        errorWidget: (c, u, e) => Container(color: baseColor),
                      ),
                      BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.46),
                        ),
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
                      child: CachedNetworkImage(
                        imageUrl: artUrl,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorWidget: (c, u, e) => Container(
                          width: 40,
                          height: 40,
                          color: Colors.black26,
                          child: Icon(Icons.music_note_rounded, color: fg),
                        ),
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
            child: CachedNetworkImage(
              imageUrl: artUrl,
              width: 208,
              height: 208,
              fit: BoxFit.cover,
              errorWidget: (c, u, e) => Container(
                width: 208,
                height: 208,
                color: Colors.white12,
                child: const Icon(
                  Icons.music_note_rounded,
                  color: Colors.white54,
                  size: 48,
                ),
              ),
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
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        width: 270,
        height: 480,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (artUrl.isNotEmpty) ...[
              CachedNetworkImage(
                imageUrl: artUrl,
                fit: BoxFit.cover,
                errorWidget: (c, u, e) => Container(color: baseColor),
              ),
              BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Container(
                  color: Colors.black.withValues(alpha: 0.34),
                ),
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
