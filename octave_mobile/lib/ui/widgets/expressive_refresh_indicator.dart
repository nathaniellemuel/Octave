import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ExpressiveRefreshIndicator extends StatefulWidget {
  const ExpressiveRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.triggerDistance = 76.0,
    this.maxPullDistance = 128.0,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final double triggerDistance;
  final double maxPullDistance;

  @override
  State<ExpressiveRefreshIndicator> createState() =>
      _ExpressiveRefreshIndicatorState();
}

class _ExpressiveRefreshIndicatorState extends State<ExpressiveRefreshIndicator>
    with TickerProviderStateMixin {
  late final AnimationController _spinController;
  late final AnimationController _settleController;
  Animation<double>? _settleAnim;

  double _pullOffset = 0;
  double _baseRotation = 0;
  bool _refreshing = false;
  bool _settling = false;
  bool _armedHaptic = false;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _settleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )
      ..addListener(() {
        final anim = _settleAnim;
        if (anim != null && mounted) {
          setState(() => _pullOffset = anim.value);
        }
      })
      ..addStatusListener((status) {
        if ((status == AnimationStatus.completed ||
                status == AnimationStatus.dismissed) &&
            _settling &&
            mounted) {
          setState(() => _settling = false);
        }
      });
  }

  @override
  void dispose() {
    _spinController.dispose();
    _settleController.dispose();
    super.dispose();
  }

  void _animatePullTo(double target) {
    _settleController.stop();
    if (!_settling && mounted) {
      setState(() => _settling = true);
    }
    _settleAnim = Tween<double>(begin: _pullOffset, end: target).animate(
      CurvedAnimation(
        parent: _settleController,
        curve: Curves.easeOutCubic,
      ),
    );
    _settleController
      ..reset()
      ..forward();
  }

  Future<void> _startRefresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _baseRotation = (_pullOffset / widget.triggerDistance) * math.pi * 1.25;
    });
    _spinController.repeat();
    _animatePullTo(widget.triggerDistance * 0.78);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        _spinController.stop();
        setState(() {
          _refreshing = false;
          _armedHaptic = false;
        });
        _animatePullTo(0);
      }
    }
  }

  void _updatePull(double next) {
    final clamped = next.clamp(0.0, widget.maxPullDistance);
    if (clamped >= widget.triggerDistance && !_armedHaptic) {
      _armedHaptic = true;
      HapticFeedback.selectionClick();
    } else if (clamped < widget.triggerDistance * 0.85 && _armedHaptic) {
      _armedHaptic = false;
    }
    if ((clamped - _pullOffset).abs() > 0.2) {
      setState(() => _pullOffset = clamped);
    }
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;

    if (notification is ScrollStartNotification) {
      if (!_refreshing) {
        _settleController.stop();
      }
      return false;
    }

    if (notification is OverscrollNotification) {
      if (!_refreshing &&
          notification.overscroll < 0 &&
          notification.metrics.pixels <= 0 &&
          notification.dragDetails != null) {
        _updatePull(_pullOffset + (-notification.overscroll * 0.65));
      }
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      if (!_refreshing) {
        if (notification.metrics.pixels < 0) {
          _updatePull(-notification.metrics.pixels * 0.85);
        } else if (_pullOffset > 0 && (notification.scrollDelta ?? 0) > 0) {
          _updatePull(_pullOffset - notification.scrollDelta!);
        }
      }
      return false;
    }

    if (notification is ScrollEndNotification) {
      if (!_refreshing && _pullOffset > 0) {
        if (_pullOffset >= widget.triggerDistance) {
          _startRefresh();
        } else {
          _armedHaptic = false;
          _animatePullTo(0);
        }
      }
      return false;
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final progress = (_pullOffset / widget.triggerDistance).clamp(0.0, 1.35);
    final visible = _pullOffset > 1.0 || _refreshing;

    return Stack(
      children: [
        NotificationListener<OverscrollIndicatorNotification>(
          onNotification: (overscroll) {
            if (overscroll.leading) {
              overscroll.disallowIndicator();
            }
            return false;
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: _handleScroll,
            child: AbsorbPointer(
              absorbing: _refreshing || _settling,
              child: widget.child,
            ),
          ),
        ),
        if (visible)
          Positioned(
            top: (_pullOffset - 26).clamp(-26.0, 88.0),
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: AnimatedBuilder(
                  animation: _spinController,
                  builder: (ctx, _) {
                    final scale = _refreshing
                        ? 1.0
                        : (0.45 + 0.55 * progress.clamp(0.0, 1.0));
                    final opacity = _refreshing
                        ? 1.0
                        : (progress * 1.4).clamp(0.0, 1.0);
                    final rotation = _refreshing
                        ? _baseRotation + _spinController.value * math.pi * 2
                        : progress * math.pi * 1.25;
                    final morphPhase = _refreshing ? _spinController.value : 0.0;

                    return Opacity(
                      opacity: opacity,
                      child: Transform.scale(
                        scale: scale,
                        child: Material(
                          elevation: 3,
                          shadowColor: Colors.black.withValues(alpha: 0.28),
                          shape: const CircleBorder(),
                          color: cs.primary,
                          child: SizedBox(
                            width: 46,
                            height: 46,
                            child: CustomPaint(
                              painter: _ScallopedExpressivePainter(
                                color: cs.onPrimary,
                                rotation: rotation,
                                morphPhase: morphPhase,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ScallopedExpressivePainter extends CustomPainter {
  const _ScallopedExpressivePainter({
    required this.color,
    required this.rotation,
    required this.morphPhase,
  });

  final Color color;
  final double rotation;
  final double morphPhase;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) * 0.38;
    const lobes = 10;
    const steps = 100;
    final amp = 0.13 + 0.03 * math.sin(morphPhase * math.pi * 2);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);

    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final theta = (i / steps) * math.pi * 2;
      final r = outerRadius * (0.82 + amp * math.cos(lobes * theta));
      final x = r * math.cos(theta);
      final y = r * math.sin(theta);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ScallopedExpressivePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.rotation != rotation ||
      oldDelegate.morphPhase != morphPhase;
}
