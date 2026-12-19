import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/settings/settings_controller.dart';
import 'wrapped_page.dart';
import 'wrapped_shapes.dart';

class WrappedHomeCard extends StatefulWidget {
  const WrappedHomeCard({super.key});

  @override
  State<WrappedHomeCard> createState() => _WrappedHomeCardState();
}

class _WrappedHomeCardState extends State<WrappedHomeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinController;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat();
  }

  @override
  void dispose() {
    _spinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final settings = context.watch<SettingsController>();

    if (now.month != DateTime.december ||
        settings.wrappedDismissedYear == now.year) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final year = now.year;
    final shortYear = (year % 100).toString().padLeft(2, '0');

    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark ? cs.primary : cs.primaryContainer;
    final onCardColor = isDark ? cs.onPrimary : cs.onPrimaryContainer;
    final badgeColor = isDark
        ? Color.alphaBlend(cs.tertiary.withValues(alpha: 0.45), cs.tertiaryContainer)
        : cs.tertiaryContainer;
    final onBadgeColor = cs.onTertiaryContainer;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Dismissible(
        key: ValueKey('wrapped-home-$year'),
        onDismissed: (_) async {
          await settings.dismissWrappedForYear(year);
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'You can still view your $year Wrapped in Settings > Statistics',
              ),
            ),
          );
        },
        child: Material(
          color: cardColor,
          borderRadius: BorderRadius.circular(30),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => WrappedPage(year: year),
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  RepaintBoundary(
                    child: SizedBox(
                      width: 60,
                      height: 60,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AnimatedBuilder(
                            animation: _spinController,
                          builder: (ctx, child) {
                            return Transform.rotate(
                              angle: _spinController.value * 2 * math.pi,
                              child: child,
                            );
                          },
                          child: CustomPaint(
                            size: const Size(60, 60),
                            painter: ScallopedBadgePainter(
                              color: badgeColor,
                              lobes: 12,
                              depth: 0.095,
                            ),
                          ),
                        ),
                        Text(
                          shortYear,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: onBadgeColor,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your $year\nWrapped is here',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: onCardColor,
                            fontWeight: FontWeight.w900,
                            height: 1.08,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'See your year in music and share it.',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: onCardColor.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.arrow_forward_rounded,
                    color: onCardColor,
                    size: 24,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
