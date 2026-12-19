import 'dart:math' as math;
import 'package:flutter/material.dart';

class ChristmasSnowOverlay extends StatefulWidget {
  const ChristmasSnowOverlay({
    super.key,
    required this.active,
    this.onFinished,
  });

  final bool active;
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
  });

  final double xFrac;
  final double startY;
  final double speed;
  final double radius;
  final double swayAmp;
  final double swayFreq;
  final double phase;
  final double alpha;
}

class _ChristmasSnowOverlayState extends State<ChristmasSnowOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_SnowFlake> _flakes;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(20261225);
    _flakes = List.generate(48, (_) {
      return _SnowFlake(
        xFrac: rng.nextDouble(),
        startY: -0.15 - rng.nextDouble() * 0.9,
        speed: 1.05 + rng.nextDouble() * 1.15,
        radius: 2.0 + rng.nextDouble() * 4.2,
        swayAmp: 10.0 + rng.nextDouble() * 20.0,
        swayFreq: 1.2 + rng.nextDouble() * 2.2,
        phase: rng.nextDouble() * math.pi * 2,
        alpha: 0.45 + rng.nextDouble() * 0.5,
      );
    });

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onFinished?.call();
        }
      });

    if (widget.active) {
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant ChristmasSnowOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _controller.forward(from: 0);
    } else if (!widget.active && oldWidget.active) {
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
    if (!widget.active && !_controller.isAnimating) {
      return const SizedBox.shrink();
    }
    final isLight = Theme.of(context).brightness == Brightness.light;
    final snowColor = isLight ? const Color(0xFF9EC5FE) : Colors.white;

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
    if (progress < 0.06) {
      fade = (progress / 0.06).clamp(0.0, 1.0);
    } else if (progress > 0.80) {
      fade = ((1.0 - progress) / 0.20).clamp(0.0, 1.0);
    }

    final paint = Paint()..isAntiAlias = true;
    for (final f in flakes) {
      final yNorm = f.startY + progress * f.speed * 1.45;
      if (yNorm < -0.05 || yNorm > 1.08) continue;
      final x = f.xFrac * size.width +
          math.sin(progress * math.pi * 2 * f.swayFreq + f.phase) * f.swayAmp;
      final y = yNorm * size.height;

      paint.color = color.withValues(alpha: (f.alpha * fade).clamp(0.0, 1.0));
      canvas.drawCircle(Offset(x, y), f.radius, paint);

      if (f.radius > 4.2) {
        paint.color =
            color.withValues(alpha: (f.alpha * fade * 0.28).clamp(0.0, 1.0));
        canvas.drawCircle(Offset(x, y), f.radius * 1.8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
