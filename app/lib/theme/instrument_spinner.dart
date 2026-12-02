import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'anywhere_theme.dart';

/// Quiet rotating arc spinner isolated in a `RepaintBoundary` that freezes to a
/// clean static activity indicator when `MediaQuery.disableAnimations` is true.
class InstrumentSpinner extends StatefulWidget {
  const InstrumentSpinner({
    super.key,
    this.size = 16,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  State<InstrumentSpinner> createState() => _InstrumentSpinnerState();
}

class _InstrumentSpinnerState extends State<InstrumentSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      _controller.stop();
      _controller.value = 0.25;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final resolvedColor = widget.color ?? AnywhereTokens.of(context).signalDone;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _InstrumentArcPainter(
              progress: disableAnimations ? 0.25 : _controller.value,
              color: resolvedColor,
              staticIndicator: disableAnimations,
            ),
          );
        },
      ),
    );
  }
}

class _InstrumentArcPainter extends CustomPainter {
  const _InstrumentArcPainter({
    required this.progress,
    required this.color,
    required this.staticIndicator,
  });

  final double progress;
  final Color color;
  final bool staticIndicator;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 2) / 2;
    final trackPaint = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final rect = Rect.fromCircle(center: center, radius: radius);
    if (staticIndicator) {
      canvas.drawArc(rect, -math.pi * 0.5, math.pi * 0.85, false, arcPaint);
      canvas.drawArc(rect, math.pi * 0.65, math.pi * 0.45, false, arcPaint);
    } else {
      final start = progress * math.pi * 2 - math.pi / 2;
      canvas.drawArc(rect, start, math.pi * 0.95, false, arcPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _InstrumentArcPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.staticIndicator != staticIndicator;
  }
}
