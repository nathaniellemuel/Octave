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

class _CloudWisp {
  const _CloudWisp({
    required this.xPhase,
    required this.yFrac,
    required this.widthFrac,
    required this.height,
    required this.speed,
    required this.alpha,
  });

  final double xPhase;
  final double yFrac;
  final double widthFrac;
  final double height;
  final double speed;
  final double alpha;
}

class _StarDot {
  const _StarDot({
    required this.xFrac,
    required this.yFrac,
    required this.radius,
    required this.phase,
    required this.twinkleSpeed,
  });

  final double xFrac;
  final double yFrac;
  final double radius;
  final double phase;
  final double twinkleSpeed;
}

class _SnowDot {
  const _SnowDot({
    required this.xFrac,
    required this.yPhase,
    required this.speed,
    required this.radius,
    required this.swayAmp,
    required this.swayPhase,
    required this.alpha,
  });

  final double xFrac;
  final double yPhase;
  final double speed;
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
  late final List<_CloudWisp> _clouds;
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
        speed: 4.5 + rng.nextDouble() * 3.0,
        length: 13.0 + rng.nextDouble() * 12.0,
        alpha: 0.08 + rng.nextDouble() * 0.07,
        strokeWidth: 1.0 + rng.nextDouble() * 0.4,
      );
    });

    _heavyDrops = List.generate(56, (_) {
      return _RainDrop(
        xFrac: rng.nextDouble(),
        yPhase: rng.nextDouble(),
        speed: 8.5 + rng.nextDouble() * 5.0,
        length: 20.0 + rng.nextDouble() * 18.0,
        alpha: 0.13 + rng.nextDouble() * 0.11,
        strokeWidth: 1.2 + rng.nextDouble() * 0.65,
      );
    });

    _clouds = const [
      _CloudWisp(
        xPhase: 0.08,
        yFrac: 0.09,
        widthFrac: 0.54,
        height: 44,
        speed: 1.0,
        alpha: 0.08,
      ),
      _CloudWisp(
        xPhase: 0.56,
        yFrac: 0.16,
        widthFrac: 0.46,
        height: 36,
        speed: 0.72,
        alpha: 0.065,
      ),
      _CloudWisp(
        xPhase: 0.30,
        yFrac: 0.25,
        widthFrac: 0.60,
        height: 46,
        speed: 0.55,
        alpha: 0.055,
      ),
      _CloudWisp(
        xPhase: 0.80,
        yFrac: 0.34,
        widthFrac: 0.42,
        height: 32,
        speed: 0.85,
        alpha: 0.05,
      ),
      _CloudWisp(
        xPhase: 0.14,
        yFrac: 0.43,
        widthFrac: 0.50,
        height: 36,
        speed: 0.62,
        alpha: 0.045,
      ),
    ];

    _stars = List.generate(18, (_) {
      return _StarDot(
        xFrac: 0.06 + rng.nextDouble() * 0.88,
        yFrac: 0.04 + rng.nextDouble() * 0.38,
        radius: 1.1 + rng.nextDouble() * 1.3,
        phase: rng.nextDouble() * math.pi * 2,
        twinkleSpeed: 1.0 + rng.nextInt(3).toDouble(),
      );
    });

    _snow = List.generate(28, (_) {
      return _SnowDot(
        xFrac: rng.nextDouble(),
        yPhase: rng.nextDouble(),
        speed: 1.0 + rng.nextDouble() * 1.2,
        radius: 1.8 + rng.nextDouble() * 2.2,
        swayAmp: 8.0 + rng.nextDouble() * 14.0,
        swayPhase: rng.nextDouble() * math.pi * 2,
        alpha: 0.14 + rng.nextDouble() * 0.14,
      );
    });

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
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
  final List<_CloudWisp> clouds;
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
    final pulse = 0.5 + 0.5 * math.sin(progress * math.pi * 2);
    final center = Offset(size.width * 0.88, size.height * 0.08);
    final radius = size.width * (0.62 + 0.06 * pulse);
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

    // Subtle slow-breathing sunbeams radiating from top-right
    final rayPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = sunColor.withValues(alpha: (isDark ? 0.035 : 0.05) + 0.015 * pulse);
    const rayCount = 5;
    for (var i = 0; i < rayCount; i++) {
      final baseAngle =
          math.pi * 0.58 + (i / (rayCount - 1)) * (math.pi * 0.36);
      final drift = math.sin(progress * math.pi * 2 + i) * 0.03;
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
                        progress * math.pi * 2 * s.twinkleSpeed + s.phase,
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
    final cloudBase = isDark ? const Color(0xFFCFD8DC) : const Color(0xFF90A4AE);
    final paint = Paint()..style = PaintingStyle.fill;

    for (final c in clouds) {
      final w = c.widthFrac * size.width;
      final totalSpan = size.width + w * 1.4;
      final rawX = ((c.xPhase + progress * c.speed) % 1.0) * totalSpan - w * 0.7;
      final y = c.yFrac * size.height;
      final baseAlpha = c.alpha * (isDark ? 1.0 : 1.15);

      // Soft multi-layered translucent cloud puffs (no heavy per-frame blur)
      paint.color = cloudBase.withValues(alpha: baseAlpha * 0.55);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rawX, y, w, c.height),
          Radius.circular(c.height * 0.5),
        ),
        paint,
      );

      paint.color = cloudBase.withValues(alpha: baseAlpha * 0.75);
      canvas.drawOval(
        Rect.fromLTWH(rawX + w * 0.12, y - c.height * 0.36, w * 0.44, c.height * 0.95),
        paint,
      );
      canvas.drawOval(
        Rect.fromLTWH(rawX + w * 0.42, y - c.height * 0.24, w * 0.40, c.height * 0.85),
        paint,
      );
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
      final t = (d.yPhase + progress * d.speed) % 1.0;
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
    // Occasional very soft upper-sky pulse (brief, non-strobing)
    double flash = 0.0;
    if (progress > 0.42 && progress < 0.445) {
      final local = (progress - 0.42) / 0.025;
      flash = math.sin(local * math.pi) * 0.065;
    } else if (progress > 0.88 && progress < 0.90) {
      final local = (progress - 0.88) / 0.02;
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
      final t = (s.yPhase + progress * s.speed) % 1.0;
      final y = t * (size.height + 24) - 12;
      final x = s.xFrac * size.width +
          math.sin(progress * math.pi * 2 * 2 + s.swayPhase) * s.swayAmp;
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
