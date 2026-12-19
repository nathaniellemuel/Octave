import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class ChristmasSnowController extends ChangeNotifier {
  final List<Offset> _pendingOrigins = [];

  void shoot({Offset origin = const Offset(48, 56)}) {
    _pendingOrigins.add(origin);
    notifyListeners();
  }

  List<Offset> takePendingOrigins() {
    if (_pendingOrigins.isEmpty) return const [];
    final out = List<Offset>.from(_pendingOrigins);
    _pendingOrigins.clear();
    return out;
  }
}

class ChristmasSnowOverlay extends StatefulWidget {
  const ChristmasSnowOverlay({
    super.key,
    required this.controller,
  });

  final ChristmasSnowController controller;

  @override
  State<ChristmasSnowOverlay> createState() => _ChristmasSnowOverlayState();
}

class _LiveSnowFlake {
  _LiveSnowFlake({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.gravity,
    required this.terminalVy,
    required this.radius,
    required this.swayAmp,
    required this.swayFreq,
    required this.phase,
    required this.alpha,
    required this.isCrystal,
    required this.angle,
    required this.spinSpeed,
  });

  double x;
  double y;
  double vx;
  double vy;
  final double gravity;
  final double terminalVy;
  final double radius;
  final double swayAmp;
  final double swayFreq;
  final double phase;
  final double alpha;
  final bool isCrystal;
  double angle;
  final double spinSpeed;
  double age = 0;
}

class _ChristmasSnowOverlayState extends State<ChristmasSnowOverlay>
    with SingleTickerProviderStateMixin {
  static const int _maxParticles = 180;
  late final Ticker _ticker;
  final List<_LiveSnowFlake> _flakes = [];
  final math.Random _rng = math.Random();
  Duration _lastElapsed = Duration.zero;
  Size _lastSize = const Size(400, 840);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.controller.addListener(_onShootEvent);
  }

  @override
  void didUpdateWidget(covariant ChristmasSnowOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onShootEvent);
      widget.controller.addListener(_onShootEvent);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onShootEvent);
    _ticker.dispose();
    super.dispose();
  }

  void _onShootEvent() {
    final origins = widget.controller.takePendingOrigins();
    if (origins.isEmpty) return;

    final maxW = _lastSize.width > 0 ? _lastSize.width : 400.0;
    for (final origin in origins) {
      for (var i = 0; i < 26; i++) {
        final isCrystal = i % 3 != 0;
        final spreadFactor = (i / 26.0) + (_rng.nextDouble() - 0.5) * 0.25;
        final launchVx = -35.0 + spreadFactor * (maxW * 0.95);
        final launchVy = -185.0 + _rng.nextDouble() * 195.0;

        _flakes.add(
          _LiveSnowFlake(
            x: origin.dx + (_rng.nextDouble() - 0.5) * 24.0,
            y: origin.dy + (_rng.nextDouble() - 0.5) * 14.0,
            vx: launchVx,
            vy: launchVy,
            gravity: 190.0 + _rng.nextDouble() * 130.0,
            terminalVy: 72.0 + _rng.nextDouble() * 78.0,
            radius: isCrystal
                ? (4.2 + _rng.nextDouble() * 4.8)
                : (2.2 + _rng.nextDouble() * 3.6),
            swayAmp: 18.0 + _rng.nextDouble() * 28.0,
            swayFreq: 1.4 + _rng.nextDouble() * 2.2,
            phase: _rng.nextDouble() * math.pi * 2,
            alpha: 0.62 + _rng.nextDouble() * 0.36,
            isCrystal: isCrystal,
            angle: _rng.nextDouble() * math.pi * 2,
            spinSpeed:
                (_rng.nextBool() ? 1 : -1) * (1.2 + _rng.nextDouble() * 2.6),
          ),
        );
      }
    }

    if (_flakes.length > _maxParticles) {
      _flakes.removeRange(0, _flakes.length - _maxParticles);
    }

    if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
    setState(() {});
  }

  void _onTick(Duration elapsed) {
    final dtSec = _lastElapsed == Duration.zero
        ? (1 / 120.0)
        : ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.001, 0.05);
    _lastElapsed = elapsed;

    final maxH = _lastSize.height > 0 ? _lastSize.height : 840.0;
    final drag = math.pow(0.24, dtSec).toDouble();

    for (var i = _flakes.length - 1; i >= 0; i--) {
      final f = _flakes[i];
      f.age += dtSec;
      f.vx *= drag;
      f.vy = math.min(f.terminalVy, f.vy + f.gravity * dtSec);

      final swayVx =
          math.cos(f.age * f.swayFreq + f.phase) * f.swayAmp;
      f.x += (f.vx + swayVx) * dtSec;
      f.y += f.vy * dtSec;
      f.angle += f.spinSpeed * dtSec;

      if (f.y > maxH + 30 || f.age > 11.0) {
        _flakes.removeAt(i);
      }
    }

    if (_flakes.isEmpty) {
      _ticker.stop();
      _lastElapsed = Duration.zero;
    }

    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_flakes.isEmpty) {
      return const SizedBox.shrink();
    }
    final isLight = Theme.of(context).brightness == Brightness.light;
    final snowColor = isLight ? const Color(0xFF6BA6FF) : Colors.white;

    return IgnorePointer(
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            _lastSize = constraints.biggest;
            return CustomPaint(
              size: Size.infinite,
              painter: _LiveSnowPainter(
                flakes: _flakes,
                color: snowColor,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LiveSnowPainter extends CustomPainter {
  const _LiveSnowPainter({
    required this.flakes,
    required this.color,
  });

  final List<_LiveSnowFlake> flakes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final dotPaint = Paint()..isAntiAlias = true;
    final armPaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final f in flakes) {
      final fadeIn = (f.age / 0.12).clamp(0.0, 1.0);
      final fadeOut = f.age > 8.5 ? ((11.0 - f.age) / 2.5).clamp(0.0, 1.0) : 1.0;
      final a = (f.alpha * fadeIn * fadeOut).clamp(0.0, 1.0);
      if (a <= 0.01) continue;

      dotPaint.color = color.withValues(alpha: a * 0.22);
      canvas.drawCircle(Offset(f.x, f.y), f.radius * 1.55, dotPaint);

      if (f.isCrystal) {
        armPaint
          ..color = color.withValues(alpha: a)
          ..strokeWidth = (f.radius * 0.22).clamp(1.0, 1.8);

        canvas.save();
        canvas.translate(f.x, f.y);
        canvas.rotate(f.angle);
        for (var k = 0; k < 6; k++) {
          final theta = k * math.pi / 3;
          final dx = math.cos(theta);
          final dy = math.sin(theta);
          canvas.drawLine(
            Offset.zero,
            Offset(dx * f.radius, dy * f.radius),
            armPaint,
          );
          if (f.radius >= 5.6) {
            final bx = dx * f.radius * 0.62;
            final by = dy * f.radius * 0.62;
            final barb = f.radius * 0.28;
            canvas.drawLine(
              Offset(bx, by),
              Offset(
                bx + math.cos(theta + 0.55) * barb,
                by + math.sin(theta + 0.55) * barb,
              ),
              armPaint,
            );
            canvas.drawLine(
              Offset(bx, by),
              Offset(
                bx + math.cos(theta - 0.55) * barb,
                by + math.sin(theta - 0.55) * barb,
              ),
              armPaint,
            );
          }
        }
        dotPaint.color = color.withValues(alpha: a);
        canvas.drawCircle(Offset.zero, f.radius * 0.2, dotPaint);
        canvas.restore();
      } else {
        dotPaint.color = color.withValues(alpha: a);
        canvas.drawCircle(Offset(f.x, f.y), f.radius, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LiveSnowPainter oldDelegate) => true;
}
