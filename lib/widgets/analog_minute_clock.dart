import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Drag dial matching TMA `AnalogMinuteClock.jsx` (0–60 minute hand).
class AnalogMinuteClock extends StatelessWidget {
  const AnalogMinuteClock({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 60,
    this.accent = const Color(0xFFF97316),
  });

  final int value;
  final int min;
  final int max;
  final Color accent;
  final ValueChanged<int> onChanged;

  int _minutesFrom(Offset local, Size size, int previous) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final dx = local.dx - cx;
    final dy = local.dy - cy;
    var deg = math.atan2(dx, -dy) * 180 / math.pi;
    if (deg < 0) deg += 360;
    var minutes = (deg / 6).round();
    if (minutes == 60) minutes = max >= 60 ? 60 : 0;
    if (max - min >= 30) {
      if (previous >= max - 8 && minutes <= 8) {
        minutes = max;
      } else if (previous <= min + 8 && minutes >= max - 8) {
        minutes = min;
      }
    }
    return minutes.clamp(min, max);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, 200.0);
        return Center(
          child: SizedBox(
            width: side,
            height: side,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => onChanged(
                _minutesFrom(d.localPosition, Size(side, side), value),
              ),
              onPanUpdate: (d) => onChanged(
                _minutesFrom(d.localPosition, Size(side, side), value),
              ),
              child: CustomPaint(
                painter: _ClockPainter(value: value, accent: accent),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ClockPainter extends CustomPainter {
  _ClockPainter({required this.value, required this.accent});

  final int value;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final faceR = size.width * (98 / 220);
    final bezel = faceR + size.width * (8 / 220);

    canvas.drawCircle(Offset(cx, cy), bezel, Paint()..color = const Color(0xFF1E293B));
    canvas.drawCircle(
      Offset(cx, cy),
      faceR + size.width * (5 / 220),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.12),
    );
    canvas.drawCircle(Offset(cx, cy), faceR, Paint()..color = const Color(0xFFF4F0E6));

    final tickOuter = size.width * (90 / 220);
    for (var i = 0; i < 60; i++) {
      final major = i % 5 == 0;
      final a = (i * 6 - 90) * math.pi / 180;
      final inner = major ? tickOuter - size.width * (12 / 220) : tickOuter - size.width * (6 / 220);
      final p1 = Offset(cx + inner * math.cos(a), cy + inner * math.sin(a));
      final p2 = Offset(cx + tickOuter * math.cos(a), cy + tickOuter * math.sin(a));
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = major ? const Color(0xFF1E293B) : const Color(0xFF94A3B8)
          ..strokeWidth = major ? 2.2 : 1
          ..strokeCap = StrokeCap.round,
      );
    }

    const marks = [(0, '0'), (15, '15'), (30, '30'), (45, '45')];
    final labelR = size.width * (68 / 220);
    for (final mark in marks) {
      final a = (mark.$1 * 6 - 90) * math.pi / 180;
      final tp = TextPainter(
        text: TextSpan(
          text: mark.$2,
          style: TextStyle(
            color: const Color(0xFF0F172A),
            fontSize: size.width * (16 / 220),
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(
          cx + labelR * math.cos(a) - tp.width / 2,
          cy + labelR * math.sin(a) - tp.height / 2,
        ),
      );
    }

    final displayDeg = value >= 60 ? 360.0 : (value % 60) * 6.0;
    final handLen = size.width * (72 / 220);
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(displayDeg * math.pi / 180);
    final hand = Path()
      ..moveTo(0, -handLen)
      ..lineTo(5.5, 14)
      ..lineTo(-5.5, 14)
      ..close();
    canvas.drawPath(hand, Paint()..color = const Color(0xFF1E293B));
    canvas.restore();

    canvas.drawCircle(Offset(cx, cy), 9, Paint()..color = accent);
    canvas.drawCircle(Offset(cx, cy), 4.2, Paint()..color = const Color(0xFFFFF7ED));
  }

  @override
  bool shouldRepaint(covariant _ClockPainter oldDelegate) {
    return oldDelegate.value != value || oldDelegate.accent != accent;
  }
}
