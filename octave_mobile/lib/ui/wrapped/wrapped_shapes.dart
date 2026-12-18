import 'dart:math' as math;
import 'package:flutter/material.dart';

Path buildScallopedPath(
  Size size, {
  int lobes = 12,
  double depth = 0.085,
  int steps = 120,
}) {
  final cx = size.width / 2;
  final cy = size.height / 2;
  final baseR = math.min(cx, cy) * (1 - depth);
  final path = Path();
  for (int i = 0; i <= steps; i++) {
    final theta = (i / steps) * math.pi * 2;
    final r = baseR * (1 + depth * math.cos(lobes * theta));
    final x = cx + r * math.cos(theta);
    final y = cy + r * math.sin(theta);
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  path.close();
  return path;
}

class ScallopedBadgeClipper extends CustomClipper<Path> {
  const ScallopedBadgeClipper({
    this.lobes = 12,
    this.depth = 0.085,
  });

  final int lobes;
  final double depth;

  @override
  Path getClip(Size size) => buildScallopedPath(
        size,
        lobes: lobes,
        depth: depth,
      );

  @override
  bool shouldReclip(covariant ScallopedBadgeClipper oldClipper) =>
      oldClipper.lobes != lobes || oldClipper.depth != depth;
}

class ScallopedBadgePainter extends CustomPainter {
  const ScallopedBadgePainter({
    required this.color,
    this.lobes = 12,
    this.depth = 0.09,
  });

  final Color color;
  final int lobes;
  final double depth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(
      buildScallopedPath(size, lobes: lobes, depth: depth),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant ScallopedBadgePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.lobes != lobes ||
      oldDelegate.depth != depth;
}

class CloverClipper extends CustomClipper<Path> {
  const CloverClipper();

  @override
  Path getClip(Size size) => buildScallopedPath(
        size,
        lobes: 4,
        depth: 0.16,
        steps: 96,
      );

  @override
  bool shouldReclip(covariant CloverClipper oldClipper) => false;
}

class OrganicBlobClipper extends CustomClipper<Path> {
  const OrganicBlobClipper(this.variant);

  final int variant;

  @override
  Path getClip(Size size) {
    switch (variant % 5) {
      case 0:
        return buildScallopedPath(size, lobes: 10, depth: 0.09);
      case 1:
        return buildScallopedPath(size, lobes: 4, depth: 0.16);
      case 2:
        return buildScallopedPath(size, lobes: 8, depth: 0.11);
      case 3:
        return Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Offset.zero & size,
              Radius.circular(size.width * 0.34),
            ),
          );
      default:
        return Path()..addOval(Offset.zero & size);
    }
  }

  @override
  bool shouldReclip(covariant OrganicBlobClipper oldClipper) =>
      oldClipper.variant != variant;
}

class SunburstPainter extends CustomPainter {
  const SunburstPainter({
    required this.rotation,
    required this.rayColor,
    this.rayCount = 12,
  });

  final double rotation;
  final Color rayColor;
  final int rayCount;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.44);
    final radius = math.max(size.width, size.height) * 0.78;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        rayColor.withValues(alpha: 0.0),
        rayColor.withValues(alpha: 0.92),
        rayColor.withValues(alpha: 0.92),
        rayColor.withValues(alpha: 0.0),
      ],
      stops: const [0.06, 0.24, 0.68, 0.88],
    ).createShader(Offset.zero & size);

    final paint = Paint()
      ..shader = shader
      ..style = PaintingStyle.fill;

    final sweep = math.pi / rayCount;
    for (int i = 0; i < rayCount; i++) {
      final start = rotation + i * sweep * 2;
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(rect, start, sweep, false)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant SunburstPainter oldDelegate) =>
      oldDelegate.rotation != rotation ||
      oldDelegate.rayColor != rayColor ||
      oldDelegate.rayCount != rayCount;
}

class ClockDialPainter extends CustomPainter {
  const ClockDialPainter({
    required this.progress,
    required this.tickColor,
    required this.highlightColor,
  });

  final double progress;
  final Color tickColor;
  final Color highlightColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = math.min(size.width, size.height) * 0.48;
    const totalTicks = 60;
    final litTicks = (totalTicks * progress.clamp(0.0, 1.0)).round();

    for (int i = 0; i < totalTicks; i++) {
      final angle = -math.pi / 2 + (i / totalTicks) * math.pi * 2;
      final isMajor = i % 5 == 0;
      final isLit = i <= litTicks;
      final tickLen = isMajor ? 22.0 : 12.0;
      final innerR = outerR - tickLen;

      final paint = Paint()
        ..color = isLit ? highlightColor : tickColor.withValues(alpha: 0.45)
        ..strokeWidth = isMajor ? 4.2 : 2.2
        ..strokeCap = StrokeCap.round;

      final p1 = Offset(
        center.dx + innerR * math.cos(angle),
        center.dy + innerR * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + outerR * math.cos(angle),
        center.dy + outerR * math.sin(angle),
      );
      canvas.drawLine(p1, p2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant ClockDialPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.tickColor != tickColor ||
      oldDelegate.highlightColor != highlightColor;
}

class WavyLinesPainter extends CustomPainter {
  const WavyLinesPainter({
    required this.phase,
    required this.lineColor,
    this.rows = 11,
  });

  final double phase;
  final Color lineColor;
  final int rows;

  @override
  void paint(Canvas canvas, Size size) {
    final top = size.height * 0.14;
    final bandHeight = size.height * 0.48;
    final spacing = bandHeight / rows;

    for (int r = 0; r < rows; r++) {
      final yBase = top + r * spacing;
      final edgeFade = (r == 0 || r == rows - 1) ? 0.35 : 0.72;
      final paint = Paint()
        ..color = lineColor.withValues(alpha: edgeFade)
        ..strokeWidth = 4.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final path = Path();
      const segments = 48;
      for (int i = 0; i <= segments; i++) {
        final x = (i / segments) * size.width;
        final wave = math.sin((i / segments) * math.pi * 10 + phase + r * 0.35);
        final y = yBase + wave * 6.5;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant WavyLinesPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.rows != rows;
}

class ZigzagLinesPainter extends CustomPainter {
  const ZigzagLinesPainter({
    required this.phase,
    required this.lineColor,
    this.rows = 12,
  });

  final double phase;
  final Color lineColor;
  final int rows;

  @override
  void paint(Canvas canvas, Size size) {
    final top = size.height * 0.13;
    final bandHeight = size.height * 0.48;
    final spacing = bandHeight / rows;
    const stepW = 24.0;

    for (int r = 0; r < rows; r++) {
      final yBase = top + r * spacing;
      final edgeFade = (r == 0 || r == rows - 1) ? 0.35 : 0.8;
      final paint = Paint()
        ..color = lineColor.withValues(alpha: edgeFade)
        ..strokeWidth = 4.0
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.miter;

      final path = Path();
      final offset = (phase * 12) % (stepW * 2);
      var x = -stepW * 2 + offset;
      var up = true;
      path.moveTo(x, yBase - 7);
      while (x < size.width + stepW * 2) {
        x += stepW;
        up = !up;
        path.lineTo(x, yBase + (up ? -7 : 7));
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant ZigzagLinesPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.rows != rows;
}

class ConcentricRingsPainter extends CustomPainter {
  const ConcentricRingsPainter({
    required this.ringColor,
    required this.pulse,
  });

  final Color ringColor;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.max(size.width, size.height) * 0.62;
    const ringGap = 22.0;
    final shift = pulse * ringGap;

    final paint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10.5;

    for (double r = 24 + shift; r < maxR; r += ringGap) {
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant ConcentricRingsPainter oldDelegate) =>
      oldDelegate.pulse != pulse || oldDelegate.ringColor != ringColor;
}

class VinylRecordPainter extends CustomPainter {
  const VinylRecordPainter({
    required this.rotation,
    required this.discColor,
    required this.grooveColor,
    required this.sheenColor,
  });

  final double rotation;
  final Color discColor;
  final Color grooveColor;
  final Color sheenColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2;

    canvas.drawCircle(center, r, Paint()..color = discColor);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    final sheenPaint = Paint()..color = sheenColor;
    final rect = Rect.fromCircle(center: Offset.zero, radius: r);
    final wedge1 = Path()
      ..moveTo(0, 0)
      ..arcTo(rect, -math.pi * 0.72, math.pi * 0.24, false)
      ..close();
    final wedge2 = Path()
      ..moveTo(0, 0)
      ..arcTo(rect, math.pi * 0.28, math.pi * 0.24, false)
      ..close();
    canvas.drawPath(wedge1, sheenPaint);
    canvas.drawPath(wedge2, sheenPaint);
    canvas.restore();

    final groovePaint = Paint()
      ..color = grooveColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (double gr = r * 0.42; gr < r * 0.96; gr += 4.2) {
      canvas.drawCircle(center, gr, groovePaint);
    }
  }

  @override
  bool shouldRepaint(covariant VinylRecordPainter oldDelegate) =>
      oldDelegate.rotation != rotation ||
      oldDelegate.discColor != discColor ||
      oldDelegate.grooveColor != grooveColor;
}

class DotCalendarPainter extends CustomPainter {
  const DotCalendarPainter({
    required this.year,
    required this.activeDays,
    required this.inactiveColor,
    required this.activeColor,
  });

  final int year;
  final Set<DateTime> activeDays;
  final Color inactiveColor;
  final Color activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    const cols = 3;
    const rows = 4;
    final padX = size.width * 0.08;
    final padY = size.height * 0.09;
    final cellW = (size.width - padX * 2) / cols;
    final cellH = (size.height - padY * 2) / rows;

    final inactivePaint = Paint()..color = inactiveColor;
    final activePaint = Paint()..color = activeColor;

    for (int m = 1; m <= 12; m++) {
      final row = (m - 1) ~/ cols;
      final col = (m - 1) % cols;
      final originX = padX + col * cellW + 6;
      final originY = padY + row * cellH + 6;
      final daysInMonth = DateTime(year, m + 1, 0).day;
      final dotStepX = (cellW - 18) / 7;
      final dotStepY = (cellH - 16) / 5;
      final dotR = math.min(dotStepX, dotStepY) * 0.34;

      for (int d = 1; d <= daysInMonth; d++) {
        final idx = d - 1;
        final dx = originX + (idx % 7) * dotStepX + dotR;
        final dy = originY + (idx ~/ 7) * dotStepY + dotR;
        final isActive = activeDays.contains(DateTime(year, m, d));
        if (isActive) {
          canvas.drawCircle(
            Offset(dx, dy),
            dotR * 1.9,
            Paint()..color = activeColor.withValues(alpha: 0.22),
          );
        }
        canvas.drawCircle(
          Offset(dx, dy),
          isActive ? dotR * 1.35 : dotR,
          isActive ? activePaint : inactivePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant DotCalendarPainter oldDelegate) =>
      oldDelegate.year != year ||
      oldDelegate.activeDays.length != activeDays.length ||
      oldDelegate.activeColor != activeColor;
}

class HourlyChartPainter extends CustomPainter {
  const HourlyChartPainter({
    required this.hourlyCounts,
    required this.peakHour,
    required this.barColor,
    required this.peakColor,
    required this.axisColor,
  });

  final List<int> hourlyCounts;
  final int peakHour;
  final Color barColor;
  final Color peakColor;
  final Color axisColor;

  @override
  void paint(Canvas canvas, Size size) {
    const padL = 16.0;
    const padR = 16.0;
    const padT = 18.0;
    const padB = 30.0;
    final chartW = size.width - padL - padR;
    final chartH = size.height - padT - padB;
    final bottomY = padT + chartH;

    final dashPaint = Paint()
      ..color = axisColor.withValues(alpha: 0.4)
      ..strokeWidth = 1.5;
    for (double x = padL; x < size.width - padR; x += 10) {
      canvas.drawLine(Offset(x, padT), Offset(math.min(x + 5, size.width - padR), padT), dashPaint);
    }

    canvas.drawLine(
      Offset(padL, bottomY),
      Offset(size.width - padR, bottomY),
      Paint()
        ..color = axisColor.withValues(alpha: 0.75)
        ..strokeWidth = 1.8,
    );

    final maxVal = hourlyCounts.fold<int>(1, (a, b) => a > b ? a : b);
    final slotW = chartW / 24;
    final barW = math.max(4.0, slotW * 0.72);

    for (int h = 0; h < 24; h++) {
      final count = h < hourlyCounts.length ? hourlyCounts[h] : 0;
      if (count <= 0) continue;
      final hRatio = (count / maxVal).clamp(0.08, 1.0);
      final hPx = chartH * hRatio;
      final x = padL + h * slotW + (slotW - barW) / 2;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, bottomY - hPx, barW, hPx),
        topLeft: const Radius.circular(3),
        topRight: const Radius.circular(3),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = h == peakHour ? peakColor : barColor,
      );
    }

    final labelHours = [0, 6, 12, 18, 23];
    for (final h in labelHours) {
      final label = '${h.toString().padLeft(2, '0')}:00';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: axisColor.withValues(alpha: 0.85),
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = (padL + (h / 23) * (chartW - tp.width)).clamp(padL, size.width - padR - tp.width);
      tp.paint(canvas, Offset(x, bottomY + 8));
    }
  }

  @override
  bool shouldRepaint(covariant HourlyChartPainter oldDelegate) =>
      oldDelegate.peakHour != peakHour ||
      oldDelegate.peakColor != peakColor ||
      oldDelegate.hourlyCounts != hourlyCounts;
}
