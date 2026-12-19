import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/settings/settings_controller.dart';

String playerSliderStyleLabel(PlayerSliderStyle style) => switch (style) {
      PlayerSliderStyle.standard => 'Standard',
      PlayerSliderStyle.standardWithBuffer => 'Standard with buffer',
      PlayerSliderStyle.wavy => 'Wavy',
      PlayerSliderStyle.slim => 'Slim',
      PlayerSliderStyle.squiggly => 'Squiggly',
    };

class PlayerSeekBar extends StatefulWidget {
  const PlayerSeekBar({
    super.key,
    required this.value,
    required this.style,
    this.bufferedValue = 0.0,
    this.isPlaying = false,
    this.enabled = true,
    this.onChanged,
    this.onChangeEnd,
  });

  final double value;
  final double bufferedValue;
  final PlayerSliderStyle style;
  final bool isPlaying;
  final bool enabled;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  State<PlayerSeekBar> createState() => _PlayerSeekBarState();
}

class _PlayerSeekBarState extends State<PlayerSeekBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveCtrl;
  bool _dragging = false;

  bool get _shouldAnimateWave =>
      widget.isPlaying &&
      (widget.style == PlayerSliderStyle.wavy ||
          widget.style == PlayerSliderStyle.squiggly);

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (_shouldAnimateWave) {
      _waveCtrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant PlayerSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shouldAnimateWave && !_waveCtrl.isAnimating) {
      _waveCtrl.repeat();
    } else if (!_shouldAnimateWave && _waveCtrl.isAnimating) {
      _waveCtrl.stop();
    }
  }

  @override
  void dispose() {
    _waveCtrl.dispose();
    super.dispose();
  }

  double _fractionForDx(double dx, double width) {
    if (width <= 0) return 0;
    return (dx / width).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final activeColor =
        widget.enabled ? cs.primary : cs.onSurface.withValues(alpha: 0.35);
    final inactiveColor = cs.onSurfaceVariant.withValues(alpha: 0.28);
    final bufferColor = cs.primary.withValues(alpha: 0.38);

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.enabled
              ? (details) {
                  final f = _fractionForDx(details.localPosition.dx, width);
                  widget.onChanged?.call(f);
                  widget.onChangeEnd?.call(f);
                }
              : null,
          onHorizontalDragStart: widget.enabled
              ? (details) {
                  setState(() => _dragging = true);
                  widget.onChanged?.call(
                    _fractionForDx(details.localPosition.dx, width),
                  );
                }
              : null,
          onHorizontalDragUpdate: widget.enabled
              ? (details) {
                  widget.onChanged?.call(
                    _fractionForDx(details.localPosition.dx, width),
                  );
                }
              : null,
          onHorizontalDragEnd: widget.enabled
              ? (_) {
                  setState(() => _dragging = false);
                  widget.onChangeEnd?.call(widget.value.clamp(0.0, 1.0));
                }
              : null,
          onHorizontalDragCancel: () {
            if (_dragging) {
              setState(() => _dragging = false);
            }
          },
          child: SizedBox(
            height: 44,
            width: double.infinity,
            child: AnimatedBuilder(
              animation: _waveCtrl,
              builder: (c, _) {
                return CustomPaint(
                  painter: _SeekBarPainter(
                    value: widget.value.clamp(0.0, 1.0),
                    bufferedValue: widget.bufferedValue.clamp(0.0, 1.0),
                    style: widget.style,
                    activeColor: activeColor,
                    inactiveColor: inactiveColor,
                    bufferColor: bufferColor,
                    wavePhase: _waveCtrl.value,
                    waveAmplitudeScale: widget.isPlaying ? 1.0 : 0.25,
                    dragging: _dragging,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class SliderStylePreview extends StatelessWidget {
  const SliderStylePreview({
    super.key,
    required this.style,
    this.color,
    this.width = 72,
    this.height = 28,
  });

  final PlayerSliderStyle style;
  final Color? color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = color ?? cs.primary;
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _SeekBarPainter(
          value: 0.54,
          bufferedValue: 0.80,
          style: style,
          activeColor: active,
          inactiveColor: active.withValues(alpha: 0.25),
          bufferColor: active.withValues(alpha: 0.42),
          wavePhase: 0.18,
          waveAmplitudeScale: 1.0,
          dragging: false,
          compact: true,
        ),
      ),
    );
  }
}

class _SeekBarPainter extends CustomPainter {
  const _SeekBarPainter({
    required this.value,
    required this.bufferedValue,
    required this.style,
    required this.activeColor,
    required this.inactiveColor,
    required this.bufferColor,
    required this.wavePhase,
    required this.waveAmplitudeScale,
    required this.dragging,
    this.compact = false,
  });

  final double value;
  final double bufferedValue;
  final PlayerSliderStyle style;
  final Color activeColor;
  final Color inactiveColor;
  final Color bufferColor;
  final double wavePhase;
  final double waveAmplitudeScale;
  final bool dragging;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final pad = compact ? 4.0 : 8.0;
    final startX = pad;
    final endX = size.width - pad;
    final trackW = math.max(1.0, endX - startX);
    final thumbX = startX + trackW * value;
    final bufferX = startX + trackW * math.max(value, bufferedValue);

    switch (style) {
      case PlayerSliderStyle.standard:
        _paintStandard(canvas, cy, startX, endX, thumbX);
      case PlayerSliderStyle.standardWithBuffer:
        _paintStandardWithBuffer(canvas, cy, startX, endX, thumbX, bufferX);
      case PlayerSliderStyle.wavy:
        _paintWavy(canvas, cy, startX, endX, thumbX, isSquiggly: false);
      case PlayerSliderStyle.slim:
        _paintSlim(canvas, cy, startX, endX, thumbX);
      case PlayerSliderStyle.squiggly:
        _paintWavy(canvas, cy, startX, endX, thumbX, isSquiggly: true);
    }
  }

  void _paintStandard(
    Canvas canvas,
    double cy,
    double startX,
    double endX,
    double thumbX,
  ) {
    final trackH = compact ? 4.0 : 4.5;
    final thumbR = compact ? 5.5 : (dragging ? 9.0 : 7.5);
    final inactivePaint = Paint()
      ..color = inactiveColor
      ..strokeWidth = trackH
      ..strokeCap = StrokeCap.round;
    final activePaint = Paint()
      ..color = activeColor
      ..strokeWidth = trackH
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(Offset(startX, cy), Offset(endX, cy), inactivePaint);
    canvas.drawLine(Offset(startX, cy), Offset(thumbX, cy), activePaint);
    canvas.drawCircle(Offset(thumbX, cy), thumbR, Paint()..color = activeColor);
  }

  void _paintStandardWithBuffer(
    Canvas canvas,
    double cy,
    double startX,
    double endX,
    double thumbX,
    double bufferX,
  ) {
    final trackH = compact ? 10.0 : 12.0;
    final gap = compact ? 4.5 : 6.0;
    final handleW = compact ? 3.2 : 4.0;
    final handleH = compact ? 22.0 : (dragging ? 32.0 : 28.0);
    final r = Radius.circular(trackH / 2);

    // Active capsule left of handle
    final activeRight = math.max(startX, thumbX - gap);
    if (activeRight > startX + 2) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(startX, cy - trackH / 2, activeRight, cy + trackH / 2),
          topLeft: r,
          bottomLeft: r,
          topRight: const Radius.circular(3),
          bottomRight: const Radius.circular(3),
        ),
        Paint()..color = activeColor,
      );
    }

    // Buffer & inactive capsules right of handle
    final rightStart = math.min(endX, thumbX + gap);
    if (endX > rightStart + 2) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(rightStart, cy - trackH / 2, endX, cy + trackH / 2),
          topLeft: const Radius.circular(3),
          bottomLeft: const Radius.circular(3),
          topRight: r,
          bottomRight: r,
        ),
        Paint()..color = inactiveColor,
      );

      final bufEnd = bufferX.clamp(rightStart, endX);
      if (bufEnd > rightStart + 2) {
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(rightStart, cy - trackH / 2, bufEnd, cy + trackH / 2),
            topLeft: const Radius.circular(3),
            bottomLeft: const Radius.circular(3),
            topRight: r,
            bottomRight: r,
          ),
          Paint()..color = bufferColor,
        );
      }

      // End stop dot
      canvas.drawCircle(
        Offset(endX - trackH * 0.45, cy),
        compact ? 1.6 : 2.0,
        Paint()..color = activeColor.withValues(alpha: 0.75),
      );
    }

    // Tall vertical pill handle
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(thumbX, cy),
          width: handleW,
          height: handleH,
        ),
        Radius.circular(handleW / 2),
      ),
      Paint()..color = activeColor,
    );
  }

  void _paintSlim(
    Canvas canvas,
    double cy,
    double startX,
    double endX,
    double thumbX,
  ) {
    final trackH = compact ? 4.0 : (dragging ? 6.5 : 4.2);
    final r = Radius.circular(trackH / 2);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(startX, cy - trackH / 2, endX, cy + trackH / 2),
        r,
      ),
      Paint()..color = inactiveColor,
    );

    if (thumbX > startX + 1) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(startX, cy - trackH / 2, thumbX, cy + trackH / 2),
          r,
        ),
        Paint()..color = activeColor,
      );
    }
  }

  void _paintWavy(
    Canvas canvas,
    double cy,
    double startX,
    double endX,
    double thumbX, {
    required bool isSquiggly,
  }) {
    final strokeW = compact ? 3.2 : 3.6;
    final amp = (compact ? 3.6 : 4.2) * waveAmplitudeScale;
    final wavelength = isSquiggly
        ? (compact ? 18.0 : 24.0)
        : (compact ? 26.0 : 38.0);
    final gap = compact ? 7.0 : 9.0;

    // Inactive straight track on the right
    final rightStart = math.min(endX, thumbX + gap);
    if (endX > rightStart) {
      canvas.drawLine(
        Offset(rightStart, cy),
        Offset(endX, cy),
        Paint()
          ..color = inactiveColor
          ..strokeWidth = strokeW
          ..strokeCap = StrokeCap.round,
      );
      if (!isSquiggly) {
        canvas.drawCircle(
          Offset(endX, cy),
          compact ? 1.8 : 2.2,
          Paint()..color = activeColor.withValues(alpha: 0.75),
        );
      }
    }

    // Active wavy path on the left
    final activeEnd = math.max(startX, thumbX - (isSquiggly ? 3.0 : 0.0));
    if (activeEnd > startX + 1) {
      final path = Path();
      final phaseRad = wavePhase * math.pi * 2;
      const step = 2.0;
      for (double x = startX; x <= activeEnd; x += step) {
        final distFromEnd = activeEnd - x;
        final taper = (distFromEnd / 10.0).clamp(0.0, 1.0);
        final y = cy +
            math.sin(((x - startX) / wavelength) * math.pi * 2 - phaseRad) *
                amp *
                taper;
        if (x == startX) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.lineTo(activeEnd, cy);

      canvas.drawPath(
        path,
        Paint()
          ..color = activeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Handle: round thumb for Wavy, vertical bar for Squiggly
    if (isSquiggly) {
      final handleW = compact ? 3.2 : 4.0;
      final handleH = compact ? 15.0 : (dragging ? 22.0 : 18.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(thumbX, cy),
            width: handleW,
            height: handleH,
          ),
          Radius.circular(handleW / 2),
        ),
        Paint()..color = activeColor,
      );
    } else {
      final thumbR = compact ? 6.0 : (dragging ? 9.5 : 8.0);
      canvas.drawCircle(
        Offset(thumbX, cy),
        thumbR,
        Paint()..color = activeColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SeekBarPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.bufferedValue != bufferedValue ||
      oldDelegate.style != style ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.inactiveColor != inactiveColor ||
      oldDelegate.wavePhase != wavePhase ||
      oldDelegate.waveAmplitudeScale != waveAmplitudeScale ||
      oldDelegate.dragging != dragging;
}
