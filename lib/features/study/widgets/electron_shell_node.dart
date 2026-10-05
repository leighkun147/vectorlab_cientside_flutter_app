import 'package:flutter/material.dart';

import '../../../data/roadmap_layout.dart';
import 'roadmap_node.dart';

class ElectronShellNode extends StatelessWidget {
  const ElectronShellNode({
    super.key,
    required this.label,
    required this.electrons,
    required this.parentState,
    this.parentClickable = false,
    this.onParentClick,
    this.onElectronClick,
  });

  final String label;
  final List<({String label, String state})> electrons;
  final String parentState;
  final bool parentClickable;
  final VoidCallback? onParentClick;
  final void Function(String label, String state)? onElectronClick;

  @override
  Widget build(BuildContext context) {
    const r = 56.0;
    final total = electrons.isEmpty ? 1 : electrons.length;

    return SizedBox(
      width: 160,
      height: 190,
      child: Column(
        children: [
          SizedBox(
            width: 160,
            height: 160,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(160, 160),
                  painter: _ShellPainter(
                    parentState: parentState,
                    electrons: electrons,
                    radius: r,
                    total: total,
                  ),
                ),
                BouncingPressable(
                  onTap: parentClickable ? onParentClick : null,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF0F172A),
                      border: Border.all(
                        color: parentState == 'current'
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF00F0FF),
                        width: 2,
                      ),
                    ),
                    child: const Center(
                      child: CircleAvatar(
                        radius: 8,
                        backgroundColor: Color(0xFF00F0FF),
                      ),
                    ),
                  ),
                ),
                for (var i = 0; i < electrons.length; i++)
                  Builder(
                    builder: (context) {
                      final pos = polarToXY(i, total, r);
                      final el = electrons[i];
                      final color = _electronColor(el.state);
                      return Positioned(
                        left: 80 + pos.x - 14,
                        top: 80 + pos.y - 14,
                        child: BouncingPressable(
                          onTap: () =>
                              onElectronClick?.call(el.label, el.state),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color.$1,
                              border: Border.all(color: color.$2, width: 2),
                            ),
                            child: Icon(
                              el.state == 'completed'
                                  ? Icons.check
                                  : el.state == 'locked'
                                      ? Icons.lock
                                      : Icons.circle,
                              size: el.state == 'current' ? 8 : 12,
                              color: color.$2,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }

  static (Color, Color) _electronColor(String state) {
    switch (state) {
      case 'completed':
        return (const Color(0xFF047857), const Color(0xFF34D399));
      case 'current':
        return (const Color(0xFF78350F), const Color(0xFFFDE68A));
      default:
        return (const Color(0xFF0F172A), const Color(0xFF475569));
    }
  }
}

class _ShellPainter extends CustomPainter {
  _ShellPainter({
    required this.parentState,
    required this.electrons,
    required this.radius,
    required this.total,
  });

  final String parentState;
  final List<({String label, String state})> electrons;
  final double radius;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ring = Paint()
      ..color = const Color(0xFF334155)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(
      center,
      58,
      ring..strokeCap = StrokeCap.round,
    );
    // dashed feel via multiple arcs — skip for simplicity
  }

  @override
  bool shouldRepaint(covariant _ShellPainter oldDelegate) =>
      oldDelegate.parentState != parentState ||
      oldDelegate.electrons != electrons;
}
