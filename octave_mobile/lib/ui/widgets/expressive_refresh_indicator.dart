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

  static ScrollPhysics physicsOf(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<_PullRefreshScope>();
    if (scope != null) {
      return _PullCancelScrollPhysics(bridge: scope.bridge);
    }
    return const AlwaysScrollableScrollPhysics(
      parent: ClampingScrollPhysics(),
    );
  }

  @override
  State<ExpressiveRefreshIndicator> createState() =>
      _ExpressiveRefreshIndicatorState();
}

class _PullRefreshBridge {
  _PullRefreshBridge({
    required this.onAddPull,
    required this.onRetractPull,
    required this.onRelease,
    required this.isLockedGetter,
  });

  final void Function(double delta) onAddPull;
  final void Function(double delta) onRetractPull;
  final VoidCallback onRelease;
  final bool Function() isLockedGetter;

  final ValueNotifier<double> pullOffset = ValueNotifier<double>(0.0);
  bool canceledInDrag = false;

  bool get isLocked => isLockedGetter();

  void dispose() {
    pullOffset.dispose();
  }
}

class _PullRefreshScope extends InheritedWidget {
  const _PullRefreshScope({
    required this.bridge,
    required super.child,
  });

  final _PullRefreshBridge bridge;

  @override
  bool updateShouldNotify(covariant _PullRefreshScope oldWidget) =>
      oldWidget.bridge != bridge;
}

class _PullCancelScrollBehavior extends MaterialScrollBehavior {
  const _PullCancelScrollBehavior(this.bridge);

  final _PullRefreshBridge bridge;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return _PullCancelScrollPhysics(bridge: bridge);
  }
}

class _PullCancelScrollPhysics extends AlwaysScrollableScrollPhysics {
  const _PullCancelScrollPhysics({
    required this.bridge,
    super.parent = const ClampingScrollPhysics(),
  });

  final _PullRefreshBridge bridge;

  @override
  _PullCancelScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _PullCancelScrollPhysics(
      bridge: bridge,
      parent: buildParent(ancestor),
    );
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (position.axis != Axis.vertical) {
      return super.applyPhysicsToUserOffset(position, offset);
    }
    if (bridge.isLocked || bridge.canceledInDrag) {
      return 0.0;
    }
    if (position.pixels <= position.minScrollExtent + 0.5 && offset > 0) {
      bridge.onAddPull(offset * 0.65);
      return 0.0;
    }
    if (bridge.pullOffset.value > 0 && offset < 0) {
      bridge.onRetractPull(-offset);
      return 0.0;
    }
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.axis == Axis.vertical &&
        (bridge.pullOffset.value > 0 ||
            bridge.canceledInDrag ||
            bridge.isLocked)) {
      return null;
    }
    return super.createBallisticSimulation(position, velocity);
  }
}

class _ExpressiveRefreshIndicatorState extends State<ExpressiveRefreshIndicator>
    with TickerProviderStateMixin {
  late final AnimationController _spinController;
  late final AnimationController _settleController;
  late final _PullRefreshBridge _bridge;
  Animation<double>? _settleAnim;

  double _baseRotation = 0;
  bool _refreshing = false;
  bool _settling = false;
  bool _armedHaptic = false;

  @override
  void initState() {
    super.initState();
    _bridge = _PullRefreshBridge(
      onAddPull: _addPull,
      onRetractPull: _retractPull,
      onRelease: _handlePointerRelease,
      isLockedGetter: () => _refreshing || _settling,
    );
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
          _bridge.pullOffset.value = anim.value;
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
    _bridge.dispose();
    super.dispose();
  }

  void _addPull(double delta) {
    if (_refreshing || _settling) return;
    _settleController.stop();
    final next =
        (_bridge.pullOffset.value + delta).clamp(0.0, widget.maxPullDistance);
    if (next >= widget.triggerDistance && !_armedHaptic) {
      _armedHaptic = true;
      HapticFeedback.selectionClick();
    }
    if ((next - _bridge.pullOffset.value).abs() > 0.15) {
      _bridge.pullOffset.value = next;
    }
  }

  void _retractPull(double delta) {
    if (_refreshing || _settling) return;
    final next =
        (_bridge.pullOffset.value - delta).clamp(0.0, widget.maxPullDistance);
    if (next < widget.triggerDistance * 0.85 && _armedHaptic) {
      _armedHaptic = false;
    }
    _bridge.pullOffset.value = next;
    if (next <= 0.0) {
      _bridge.canceledInDrag = true;
    }
  }

  void _handlePointerRelease() {
    _bridge.canceledInDrag = false;
    if (_refreshing) return;
    final current = _bridge.pullOffset.value;
    if (current <= 0) return;
    if (current >= widget.triggerDistance) {
      _startRefresh();
    } else {
      _armedHaptic = false;
      _animatePullTo(0);
    }
  }

  void _animatePullTo(double target) {
    _settleController.stop();
    if (!_settling && mounted) {
      setState(() => _settling = true);
    }
    _settleAnim = Tween<double>(
      begin: _bridge.pullOffset.value,
      end: target,
    ).animate(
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
      _baseRotation =
          (_bridge.pullOffset.value / widget.triggerDistance) * math.pi * 1.25;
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return _PullRefreshScope(
      bridge: _bridge,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) {
          _bridge.canceledInDrag = false;
        },
        onPointerUp: (_) => _handlePointerRelease(),
        onPointerCancel: (_) => _handlePointerRelease(),
        child: Stack(
          children: [
            NotificationListener<OverscrollIndicatorNotification>(
              onNotification: (overscroll) {
                if (overscroll.leading) {
                  overscroll.disallowIndicator();
                }
                return false;
              },
              child: ScrollConfiguration(
                behavior: _PullCancelScrollBehavior(_bridge),
                child: AbsorbPointer(
                  absorbing: _refreshing || _settling,
                  child: widget.child,
                ),
              ),
            ),
            ValueListenableBuilder<double>(
              valueListenable: _bridge.pullOffset,
              builder: (ctx, pullOffset, _) {
                final visible = pullOffset > 1.0 || _refreshing;
                if (!visible) return const SizedBox.shrink();
                final progress =
                    (pullOffset / widget.triggerDistance).clamp(0.0, 1.35);

                return Positioned(
                  top: (pullOffset - 26).clamp(-26.0, 88.0),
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
                              ? _baseRotation +
                                  _spinController.value * math.pi * 2
                              : progress * math.pi * 1.25;
                          final morphPhase =
                              _refreshing ? _spinController.value : 0.0;

                          return Opacity(
                            opacity: opacity,
                            child: Transform.scale(
                              scale: scale,
                              child: Material(
                                elevation: 3,
                                shadowColor:
                                    Colors.black.withValues(alpha: 0.28),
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
                );
              },
            ),
          ],
        ),
      ),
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
