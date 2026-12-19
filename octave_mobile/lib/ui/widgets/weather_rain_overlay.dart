import 'dart:math' as math;
import 'package:flutter/material.dart';

class WeatherRainOverlay extends StatefulWidget {
  const WeatherRainOverlay({
    super.key,
    required this.active,
  });

  final bool active;

  @override
  State<WeatherRainOverlay> createState() => _WeatherRainOverlayState();
}

class _RainDrop {
  const _RainDrop({
    required this.xFrac,
    required this.yPhase,
    required this.speed,
    required this.length,
    required this.alpha,
    required this.strokeWidth,
  });

  final double xFrac;
  final double yPhase;
  final double speed;
  final double length;
  final double alpha;
  final double strokeWidth;
}

class _WeatherRainOverlayState extends State<WeatherRainOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_RainDrop> _drops;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(202604);
    _drops = List.generate(24, (_) {
      return _RainDrop(
        xFrac: rng.nextDouble(),
        yPhase: rng.nextDouble(),
        speed: 0.75 + rng.nextDouble() * 0.65,
        length: 14.0 + rng.nextDouble() * 14.0,
        alpha: 0.08 + rng.nextDouble() * 0.09,
        strokeWidth: 1.0 + rng.nextDouble() * 0.45,
      );
    });

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    if (widget.active) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant WeatherRainOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return const SizedBox.shrink();
    final color = Theme.of(context).colorScheme.primary;
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (ctx, _) => CustomPaint(
            size: Size.infinite,
            painter: _RainPainter(
              drops: _drops,
              progress: _controller.value,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

class _RainPainter extends CustomPainter {
  const _RainPainter({
    required this.drops,
    required this.progress,
    required this.color,
  });

  final List<_RainDrop> drops;
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    const slantX = -3.2;
    for (final d in drops) {
      final t = (d.yPhase + progress * d.speed) % 1.0;
      final y = t * (size.height + 40) - 20;
      final x = d.xFrac * size.width + t * slantX * 14;
      paint
        ..color = color.withValues(alpha: d.alpha)
        ..strokeWidth = d.strokeWidth;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + slantX, y + d.length),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RainPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
