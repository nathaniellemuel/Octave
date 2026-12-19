import 'dart:math' as math;
import 'package:flutter/material.dart';

class ChristmasSnowOverlay extends StatefulWidget {
  const ChristmasSnowOverlay({
    super.key,
    required this.burstId,
    this.onFinished,
  });

  final int burstId;
  final VoidCallback? onFinished;

  @override
  State<ChristmasSnowOverlay> createState() => _ChristmasSnowOverlayState();
}

class _SnowFlake {
  const _SnowFlake({
    required this.xFrac,
    required this.startY,
    required this.speed,
    required this.radius,
    required this.swayAmp,
    required this.swayFreq,
    required this.phase,
    required this.alpha,
    required this.isCrystal,
    required this.spinSpeed,
  });

  final double xFrac;
  final double startY;
  final double speed;
  final double radius;
  final double swayAmp;
  final double swayFreq;
  final double phase;
  final double alpha;
  final bool isCrystal;
  final double spinSpeed;
}

class _ChristmasSnowOverlayState extends State<ChristmasSnowOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late List<_SnowFlake> _flakes;

  List<_SnowFlake> _generateFlakes(int seed) {
    final rng = math.Random(20261225 + seed * 37);
    return List.generate(64, (i) {
      final immediateWave = i < 24;
      final isCrystal = i % 3 != 0;
      return _SnowFlake(
        xFrac: rng.nextDouble(),
        startY: immediateWave
            ? (-0.02 + rng.nextDouble() * 0.16)
            : (-0.65 + rng.nextDouble() * 0.63),
        speed: 0.85 + rng.nextDouble() * 0.95,
        radius: isCrystal
            ? (4.2 + rng.nextDouble() * 4.8)
            : (2.2 + rng.nextDouble() * 3.8),
        swayAmp: 12.0 + rng.nextDouble() * 24.0,
        swayFreq: 1.1 + rng.nextDouble() * 2.0,
        phase: rng.nextDouble() * math.pi * 2,
        alpha: 0.58 + rng.nextDouble() * 0.40,
        isCrystal: isCrystal,
        spinSpeed: (rng.nextBool() ? 1 : -1) * (1.2 + rng.nextDouble() * 2.4),
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _flakes = _generateFlakes(widget.burstId);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 8500),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onFinished?.call();
        }
      });

    if (widget.burstId > 0) {
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant ChristmasSnowOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.burstId > oldWidget.burstId) {
      _flakes = _generateFlakes(widget.burstId);
      _controller.forward(from: 0);
    } else if (widget.burstId == 0 && oldWidget.burstId > 0) {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.burstId == 0 || !_controller.isAnimating) {
      return const SizedBox.shrink();
    }
    final isLight = Theme.of(context).brightness == Brightness.light;
    final snowColor = isLight ? const Color(0xFF6BA6FF) : Colors.white;

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (ctx, _) {
            return CustomPaint(
              size: Size.infinite,
              painter: _SnowPainter(
                flakes: _flakes,
                progress: _controller.value,
                color: snowColor,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  const _SnowPainter({
    required this.flakes,
    required this.progress,
    required this.color,
  });

  final List<_SnowFlake> flakes;
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    double fade = 1.0;
    if (progress < 0.03) {
      fade = (progress / 0.03).clamp(0.0, 1.0);
    } else if (progress > 0.78) {
      fade = ((1.0 - progress) / 0.22).clamp(0.0, 1.0);
    }

    final dotPaint = Paint()..isAntiAlias = true;
    final armPaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final f in flakes) {
      final yNorm = f.startY + progress * f.speed * 1.45;
      if (yNorm < -0.06 || yNorm > 1.08) continue;

      final x = f.xFrac * size.width +
          math.sin(progress * math.pi * 2 * f.swayFreq + f.phase) * f.swayAmp;
      final y = yNorm * size.height;
      final a = (f.alpha * fade).clamp(0.0, 1.0);

      // Soft ambient glow halo
      dotPaint.color = color.withValues(alpha: a * 0.22);
      canvas.drawCircle(Offset(x, y), f.radius * 1.55, dotPaint);

      if (f.isCrystal) {
        final angle = f.phase + progress * math.pi * 2 * f.spinSpeed;
        armPaint
          ..color = color.withValues(alpha: a)
          ..strokeWidth = (f.radius * 0.22).clamp(1.0, 1.8);

        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(angle);
        for (var k = 0; k < 6; k++) {
          final theta = k * math.pi / 3;
          final dx = math.cos(theta);
          final dy = math.sin(theta);
          canvas.drawLine(
            Offset.zero,
            Offset(dx * f.radius, dy * f.radius),
            armPaint,
          );
          if (f.radius >= 5.8) {
            final bx = dx * f.radius * 0.62;
            final by = dy * f.radius * 0.62;
            final barb = f.radius * 0.28;
            final a1 = theta + 0.55;
            final a2 = theta - 0.55;
            canvas.drawLine(
              Offset(bx, by),
              Offset(bx + math.cos(a1) * barb, by + math.sin(a1) * barb),
              armPaint,
            );
            canvas.drawLine(
              Offset(bx, by),
              Offset(bx + math.cos(a2) * barb, by + math.sin(a2) * barb),
              armPaint,
            );
          }
        }
        dotPaint.color = color.withValues(alpha: a);
        canvas.drawCircle(Offset.zero, f.radius * 0.2, dotPaint);
        canvas.restore();
      } else {
        dotPaint.color = color.withValues(alpha: a);
        canvas.drawCircle(Offset(x, y), f.radius, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
