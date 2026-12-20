import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/weather_theme_controller.dart';

class WeatherAmbienceOverlay extends StatefulWidget {
  const WeatherAmbienceOverlay({
    super.key,
    required this.ambience,
  });

  final WeatherAmbience ambience;

  @override
  State<WeatherAmbienceOverlay> createState() => _WeatherAmbienceOverlayState();
}

class _RainDrop {
  const _RainDrop({
    required this.xFrac,
    required this.yPhase,
    required this.cycles,
    required this.length,
    required this.alpha,
    required this.strokeWidth,
  });

  final double xFrac;
  final double yPhase;
  final int cycles;
  final double length;
  final double alpha;
  final double strokeWidth;
}

class _CloudBank {
  const _CloudBank({
    required this.xPhase,
    required this.yFrac,
    required this.widthFrac,
    required this.height,
    required this.cycles,
    required this.alpha,
  });

  final double xPhase;
  final double yFrac;
  final double widthFrac;
  final double height;
  final int cycles;
  final double alpha;
}

class _StarDot {
  const _StarDot({
    required this.xFrac,
    required this.yFrac,
    required this.radius,
    required this.phase,
    required this.twinkleCycles,
  });

  final double xFrac;
  final double yFrac;
  final double radius;
  final double phase;
  final int twinkleCycles;
}

class _SnowDot {
  const _SnowDot({
    required this.xFrac,
    required this.yPhase,
    required this.cycles,
    required this.radius,
    required this.swayAmp,
    required this.swayPhase,
    required this.alpha,
  });

  final double xFrac;
  final double yPhase;
  final int cycles;
  final double radius;
  final double swayAmp;
  final double swayPhase;
  final double alpha;
}

class _WeatherAmbienceOverlayState extends State<WeatherAmbienceOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_RainDrop> _lightDrops;
  late final List<_RainDrop> _heavyDrops;
  late final List<_CloudBank> _clouds;
  late final List<_StarDot> _stars;
  late final List<_SnowDot> _snow;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(202604);

    _lightDrops = List.generate(22, (_) {
      return _RainDrop(
        xFrac: rng.nextDouble(),
        yPhase: rng.nextDouble(),
        cycles: 12 + rng.nextInt(6),
        length: 13.0 + rng.nextDouble() * 12.0,
        alpha: 0.08 + rng.nextDouble() * 0.07,
        strokeWidth: 1.0 + rng.nextDouble() * 0.4,
      );
    });

    _heavyDrops = List.generate(56, (_) {
      return _RainDrop(
        xFrac: rng.nextDouble(),
        yPhase: rng.nextDouble(),
        cycles: 22 + rng.nextInt(10),
        length: 20.0 + rng.nextDouble() * 18.0,
        alpha: 0.13 + rng.nextDouble() * 0.11,
        strokeWidth: 1.2 + rng.nextDouble() * 0.65,
      );
    });

    _clouds = const [
      _CloudBank(
        xPhase: 0.05,
        yFrac: 0.07,
        widthFrac: 0.78,
        height: 92,
        cycles: 1,
        alpha: 0.11,
      ),
      _CloudBank(
        xPhase: 0.42,
        yFrac: 0.15,
        widthFrac: 0.68,
        height: 78,
        cycles: 1,
        alpha: 0.09,
      ),
      _CloudBank(
        xPhase: 0.76,
        yFrac: 0.23,
        widthFrac: 0.84,
        height: 96,
        cycles: 1,
        alpha: 0.075,
      ),
      _CloudBank(
        xPhase: 0.22,
        yFrac: 0.33,
        widthFrac: 0.64,
        height: 72,
        cycles: 2,
        alpha: 0.06,
      ),
    ];

    _stars = List.generate(18, (_) {
      return _StarDot(
        xFrac: 0.06 + rng.nextDouble() * 0.88,
        yFrac: 0.04 + rng.nextDouble() * 0.38,
        radius: 1.1 + rng.nextDouble() * 1.3,
        phase: rng.nextDouble() * math.pi * 2,
        twinkleCycles: 3 + rng.nextInt(5),
      );
    });

    _snow = List.generate(28, (_) {
      return _SnowDot(
        xFrac: rng.nextDouble(),
        yPhase: rng.nextDouble(),
        cycles: 2 + rng.nextInt(3),
        radius: 1.8 + rng.nextDouble() * 2.2,
        swayAmp: 8.0 + rng.nextDouble() * 14.0,
        swayPhase: rng.nextDouble() * math.pi * 2,
        alpha: 0.14 + rng.nextDouble() * 0.14,
      );
    });

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 36),
    );
    if (widget.ambience != WeatherAmbience.none) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant WeatherAmbienceOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final active = widget.ambience != WeatherAmbience.none;
    if (active && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!active && _controller.isAnimating) {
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
    if (widget.ambience == WeatherAmbience.none) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (ctx, _) => CustomPaint(
            size: Size.infinite,
            painter: _WeatherAmbiencePainter(
              ambience: widget.ambience,
              progress: _controller.value,
              primary: cs.primary,
              isDark: isDark,
              lightDrops: _lightDrops,
              heavyDrops: _heavyDrops,
              clouds: _clouds,
              stars: _stars,
              snow: _snow,
            ),
          ),
        ),
      ),
    );
  }
}

class _WeatherAmbiencePainter extends CustomPainter {
  const _WeatherAmbiencePainter({
    required this.ambience,
    required this.progress,
    required this.primary,
    required this.isDark,
    required this.lightDrops,
    required this.heavyDrops,
    required this.clouds,
    required this.stars,
    required this.snow,
  });

  final WeatherAmbience ambience;
  final double progress;
  final Color primary;
  final bool isDark;
  final List<_RainDrop> lightDrops;
  final List<_RainDrop> heavyDrops;
  final List<_CloudBank> clouds;
  final List<_StarDot> stars;
  final List<_SnowDot> snow;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    switch (ambience) {
      case WeatherAmbience.none:
        return;
      case WeatherAmbience.sunny:
        _paintSunny(canvas, size);
      case WeatherAmbience.clearNight:
        _paintClearNight(canvas, size);
      case WeatherAmbience.cloudy:
        _paintCloudy(canvas, size);
      case WeatherAmbience.lightRain:
        _paintRain(canvas, size, lightDrops, slantX: -3.2, heavy: false);
      case WeatherAmbience.heavyRain:
        _paintRain(canvas, size, heavyDrops, slantX: -5.2, heavy: true);
      case WeatherAmbience.thunderstorm:
        _paintRain(canvas, size, heavyDrops, slantX: -5.8, heavy: true);
        _paintLightning(canvas, size);
      case WeatherAmbience.snowy:
        _paintSnow(canvas, size);
    }
  }

  void _paintSunny(Canvas canvas, Size size) {
    final pulse = 0.5 + 0.5 * math.sin(progress * math.pi * 6);
    final center = Offset(size.width * 0.88, size.height * 0.08);
    final radius = size.width * (0.62 + 0.05 * pulse);
    const sunColor = Color(0xFFFFC145);

    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          sunColor.withValues(alpha: (isDark ? 0.13 : 0.16) + 0.03 * pulse),
          sunColor.withValues(alpha: isDark ? 0.05 : 0.07),
          sunColor.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, glowPaint);

    final rayPaint = Paint()
      ..style = PaintingStyle.fill
      ..color =
          sunColor.withValues(alpha: (isDark ? 0.035 : 0.05) + 0.015 * pulse);
    const rayCount = 5;
    for (var i = 0; i < rayCount; i++) {
      final baseAngle =
          math.pi * 0.58 + (i / (rayCount - 1)) * (math.pi * 0.36);
      final drift = math.sin(progress * math.pi * 6 + i) * 0.03;
      final a1 = baseAngle + drift - 0.035;
      final a2 = baseAngle + drift + 0.035;
      final len = size.width * (0.72 + (i % 2) * 0.14);
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..lineTo(center.dx + math.cos(a1) * len, center.dy + math.sin(a1) * len)
        ..lineTo(center.dx + math.cos(a2) * len, center.dy + math.sin(a2) * len)
        ..close();
      canvas.drawPath(path, rayPaint);
    }
  }

  void _paintClearNight(Canvas canvas, Size size) {
    final moonCenter = Offset(size.width * 0.84, size.height * 0.09);
    final haloRadius = size.width * 0.38;
    const moonTint = Color(0xFF9FA8DA);
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          moonTint.withValues(alpha: isDark ? 0.12 : 0.09),
          moonTint.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: moonCenter, radius: haloRadius));
    canvas.drawCircle(moonCenter, haloRadius, haloPaint);

    final starPaint = Paint()..style = PaintingStyle.fill;
    final starBaseColor = isDark ? Colors.white : const Color(0xFF5C6BC0);
    for (final s in stars) {
      final twinkle = 0.35 +
          0.65 *
              (0.5 +
                  0.5 *
                      math.sin(
                        progress * math.pi * 2 * s.twinkleCycles + s.phase,
                      ));
      starPaint.color =
          starBaseColor.withValues(alpha: (isDark ? 0.24 : 0.16) * twinkle);
      canvas.drawCircle(
        Offset(s.xFrac * size.width, s.yFrac * size.height),
        s.radius,
        starPaint,
      );
    }
  }

  void _paintCloudy(Canvas canvas, Size size) {
    final cloudBase = isDark ? const Color(0xFFDCE4EA) : const Color(0xFF90A4AE);

    // Gentle overcast atmospheric mist wash at the top
    final topWash = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          cloudBase.withValues(alpha: isDark ? 0.07 : 0.09),
          cloudBase.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.34));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height * 0.34), topWash);

    // Soft feathered radial-gradient cloud banks (zero hard edges, seamless wrap)
    const puffOffsets = <({double dx, double dy, double rx, double ry, double w})>[
      (dx: 0.22, dy: 0.56, rx: 0.26, ry: 0.44, w: 0.72),
      (dx: 0.44, dy: 0.42, rx: 0.30, ry: 0.52, w: 1.00),
      (dx: 0.66, dy: 0.50, rx: 0.28, ry: 0.46, w: 0.86),
      (dx: 0.82, dy: 0.58, rx: 0.22, ry: 0.38, w: 0.62),
    ];

    for (final c in clouds) {
      final w = c.widthFrac * size.width;
      final totalSpan = size.width + w * 2.0;
      final t = (c.xPhase + progress * c.cycles) % 1.0;
      final leftX = t * totalSpan - w;
      final topY = c.yFrac * size.height;
      final baseAlpha = c.alpha * (isDark ? 1.0 : 1.2);

      for (final p in puffOffsets) {
        final cx = leftX + w * p.dx;
        final cy = topY + c.height * p.dy;
        final rx = w * p.rx;
        final ry = c.height * p.ry;
        if (cx + rx < 0 || cx - rx > size.width) continue;

        final a = baseAlpha * p.w;
        canvas.save();
        canvas.translate(cx, cy);
        canvas.scale(1.0, ry / rx);
        final puffPaint = Paint()
          ..shader = RadialGradient(
            colors: [
              cloudBase.withValues(alpha: a),
              cloudBase.withValues(alpha: a * 0.42),
              cloudBase.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.52, 1.0],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: rx));
        canvas.drawCircle(Offset.zero, rx, puffPaint);
        canvas.restore();
      }
    }
  }

  void _paintRain(
    Canvas canvas,
    Size size,
    List<_RainDrop> drops, {
    required double slantX,
    required bool heavy,
  }) {
    if (heavy) {
      final mistPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            primary.withValues(alpha: isDark ? 0.08 : 0.06),
            primary.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.35));
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, size.height * 0.35),
        mistPaint,
      );
    }

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    for (final d in drops) {
      final t = (d.yPhase + progress * d.cycles) % 1.0;
      final y = t * (size.height + 50) - 25;
      final x = (d.xFrac * size.width + t * slantX * 14) % (size.width + 40);
      paint
        ..color = primary.withValues(alpha: d.alpha)
        ..strokeWidth = d.strokeWidth;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + slantX, y + d.length),
        paint,
      );
    }
  }

  void _paintLightning(Canvas canvas, Size size) {
    double flash = 0.0;
    if (progress > 0.24 && progress < 0.25) {
      final local = (progress - 0.24) / 0.01;
      flash = math.sin(local * math.pi) * 0.06;
    } else if (progress > 0.72 && progress < 0.728) {
      final local = (progress - 0.72) / 0.008;
      flash = math.sin(local * math.pi) * 0.05;
    }
    if (flash <= 0.001) return;
    final flashPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFE8EAF6).withValues(alpha: flash),
          const Color(0xFFE8EAF6).withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.45));
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.45),
      flashPaint,
    );
  }

  void _paintSnow(Canvas canvas, Size size) {
    final snowColor = isDark ? Colors.white : const Color(0xFF90CAF9);
    final paint = Paint()..style = PaintingStyle.fill;
    for (final s in snow) {
      final t = (s.yPhase + progress * s.cycles) % 1.0;
      final y = t * (size.height + 24) - 12;
      final x = s.xFrac * size.width +
          math.sin(progress * math.pi * 2 * 6 + s.swayPhase) * s.swayAmp;
      paint.color = snowColor.withValues(alpha: s.alpha);
      canvas.drawCircle(Offset(x, y), s.radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WeatherAmbiencePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.ambience != ambience ||
      oldDelegate.primary != primary ||
      oldDelegate.isDark != isDark;
}
