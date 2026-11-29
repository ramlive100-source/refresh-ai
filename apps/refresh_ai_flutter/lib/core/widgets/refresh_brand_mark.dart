import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/theme/app_colors.dart';

/// Distinctive geometric vector brand mark for REFRESH AI.
class RefreshAiBrandMark extends StatelessWidget {
  const RefreshAiBrandMark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = RefreshAiPalette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BrandMarkPainter(
          bgColor: palette.bgSecondary,
          silverColor: palette.silverBright,
          silverMuted: palette.silverMetallic,
          accentColor: palette.accent,
          borderColor: palette.borderStrong,
        ),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter({
    required this.bgColor,
    required this.silverColor,
    required this.silverMuted,
    required this.accentColor,
    required this.borderColor,
  });

  final Color bgColor;
  final Color silverColor;
  final Color silverMuted;
  final Color accentColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;

    canvas.drawCircle(center, radius * 0.96, Paint()..color = bgColor);
    canvas.drawCircle(
      center,
      radius * 0.94,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, size.width * 0.04)
        ..color = borderColor,
    );

    // Precision metallic arc + deep red telemetry segment
    final ringRect = Rect.fromCircle(center: center, radius: radius * 0.72);
    canvas.drawArc(
      ringRect,
      -math.pi * 0.72,
      math.pi * 1.25,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(1.4, size.width * 0.065)
        ..color = silverMuted.withValues(alpha: 0.75),
    );
    canvas.drawArc(
      ringRect,
      math.pi * 0.68,
      math.pi * 0.42,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(1.6, size.width * 0.075)
        ..color = accentColor,
    );

    // Geometric precision "R" spine & loop
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = math.max(1.6, size.width * 0.085)
      ..color = silverColor;

    final left = center.dx - radius * 0.24;
    final top = center.dy - radius * 0.34;
    final bottom = center.dy + radius * 0.34;
    final midY = center.dy + radius * 0.02;
    final right = center.dx + radius * 0.24;

    final rPath = Path()
      ..moveTo(left, bottom)
      ..lineTo(left, top)
      ..lineTo(center.dx + radius * 0.08, top)
      ..quadraticBezierTo(right, top, right, (top + midY) / 2)
      ..quadraticBezierTo(right, midY, center.dx + radius * 0.05, midY)
      ..lineTo(left, midY)
      ..moveTo(center.dx + radius * 0.03, midY)
      ..lineTo(right, bottom);
    canvas.drawPath(rPath, stroke);

    // Subtle crimson node dot at upper-right quadrant
    canvas.drawCircle(
      Offset(center.dx + radius * 0.48, center.dy - radius * 0.48),
      math.max(1.5, size.width * 0.06),
      Paint()..color = accentColor,
    );
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) =>
      oldDelegate.bgColor != bgColor ||
      oldDelegate.silverColor != silverColor ||
      oldDelegate.accentColor != accentColor;
}

