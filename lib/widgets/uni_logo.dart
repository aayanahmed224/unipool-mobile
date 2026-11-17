import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// UniPool mark: a route line bent into a "U" (UniPool), starting at a ring
/// (pickup) and ending at an amber map pin (campus). Drawn in code so the
/// same shape is used for the app icon, splash and headers.
class UniLogo extends StatelessWidget {
  final double size;

  /// Pine rounded-square background (app icon style).
  final bool withBackground;

  /// Single-colour white version (notification icon).
  final bool mono;

  /// 0..1: how much of the route line is drawn (for the intro animation).
  final double progress;

  const UniLogo({
    super.key,
    this.size = 64,
    this.withBackground = true,
    this.mono = false,
    this.progress = 1,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: UniLogoPainter(
          withBackground: withBackground,
          mono: mono,
          progress: progress,
          markScale: withBackground ? 0.86 : 1,
        ),
      ),
    );
  }
}

class UniLogoPainter extends CustomPainter {
  final bool withBackground;
  final bool mono;
  final double progress;

  /// Mark ko kitna chhota karke beech mein rakhein (adaptive icon ke liye).
  final double markScale;

  UniLogoPainter({
    this.withBackground = true,
    this.mono = false,
    this.progress = 1,
    this.markScale = 1,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Sab kuch 1024x1024 grid par design hai
    final s = size.width / 1024;
    canvas.save();
    canvas.scale(s);

    if (withBackground) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, 1024, 1024),
          const Radius.circular(232),
        ),
        Paint()..color = AppColors.pine,
      );
    }

    // Mark ko center ke gird scale karo
    canvas.translate(512, 512);
    canvas.scale(markScale);
    canvas.translate(-512, -454); // design ka visual center (y=454)

    final lineColor = Colors.white;
    final accent = mono ? Colors.white : AppColors.signal;
    final hole = mono ? Colors.transparent : AppColors.pine;

    // Route: start (318,330) -> down -> U bend -> up towards the pin
    const r = 194.0;
    final route = Path()
      ..moveTo(318, 330)
      ..lineTo(318, 600)
      ..arcToPoint(
        const Offset(318 + 2 * r, 600),
        radius: const Radius.circular(r),
        clockwise: false,
      )
      ..lineTo(318 + 2 * r, 420);

    final linePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 104
      ..strokeCap = StrokeCap.round;

    final p = progress.clamp(0.0, 1.0);
    if (p > 0) {
      for (final metric in route.computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * p), linePaint);
      }
    }

    // Start ring (pickup)
    canvas.drawCircle(const Offset(318, 330), 92, Paint()..color = accent);
    if (mono) {
      canvas.drawCircle(
        const Offset(318, 330),
        40,
        Paint()..blendMode = BlendMode.clear,
      );
    } else {
      canvas.drawCircle(const Offset(318, 330), 40, Paint()..color = hole);
    }

    // Campus pin, appears at the end of the animation
    final pinT = ((p - 0.75) / 0.25).clamp(0.0, 1.0);
    if (pinT > 0) {
      canvas.save();
      const tip = Offset(318 + 2 * r, 430);
      canvas.translate(tip.dx, tip.dy);
      canvas.scale(Curves.easeOutBack.transform(pinT));
      canvas.translate(-tip.dx, -tip.dy);
      _drawPin(canvas, tip, accent, hole);
      canvas.restore();
    }

    canvas.restore();
  }

  void _drawPin(Canvas canvas, Offset tip, Color fill, Color holeColor) {
    const headR = 118.0;
    final center = Offset(tip.dx, tip.dy - 250);
    // Teardrop: circle + two tangents meeting at the tip
    final d = (tip - center).distance;
    final a = math.acos(headR / d);
    final base = math.atan2(tip.dy - center.dy, tip.dx - center.dx);
    final p1 = center + Offset.fromDirection(base - a, headR);
    final p2 = center + Offset.fromDirection(base + a, headR);
    final pin = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(p1.dx, p1.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: headR),
        base - a,
        -(2 * math.pi - 2 * a),
        false,
      )
      ..lineTo(p2.dx, p2.dy)
      ..close();

    if (!mono) {
      // Pine outline taake pin white line se alag nazar aaye
      canvas.drawPath(
        pin,
        Paint()
          ..color = AppColors.pine
          ..style = PaintingStyle.stroke
          ..strokeWidth = 36
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.drawPath(pin, Paint()..color = fill);
    if (mono) {
      canvas.drawCircle(center, 46, Paint()..blendMode = BlendMode.clear);
    } else {
      canvas.drawCircle(center, 46, Paint()..color = holeColor);
    }
  }

  @override
  bool shouldRepaint(UniLogoPainter old) =>
      old.progress != progress ||
      old.mono != mono ||
      old.withBackground != withBackground ||
      old.markScale != markScale;
}
