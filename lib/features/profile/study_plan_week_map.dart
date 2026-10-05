import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/study_plan.dart';

/// Same boardwalk as the Mini App `StudyPlanWeekMap` (viewBox 450×1180).
const _pathDStart = Offset(225, 1120);

Path studyPlanBoardwalkPath() {
  return Path()
    ..moveTo(225, 1120)
    ..cubicTo(360, 1060, 400, 980, 280, 920)
    ..cubicTo(140, 850, 60, 780, 180, 720)
    ..cubicTo(320, 650, 420, 590, 300, 530)
    ..cubicTo(160, 470, 70, 410, 190, 360)
    ..cubicTo(330, 300, 420, 250, 300, 200)
    ..cubicTo(170, 150, 90, 170, 150, 120)
    ..cubicTo(190, 85, 210, 95, 225, 105);
}

List<Offset> studyPlanStationPoints(int count) {
  if (count < 1) return const [];
  final metric = studyPlanBoardwalkPath().computeMetrics().first;
  final length = metric.length;
  return [
    for (var i = 0; i < count; i++)
      metric
          .getTangentForOffset(
            (count == 1 ? 0.5 : 0.04 + (i / (count - 1)) * 0.92) * length,
          )!
          .position,
  ];
}

const _stationColors = [
  Color(0xFF38BDF8),
  Color(0xFFF43F5E),
  Color(0xFFA78BFA),
  Color(0xFFFBBF24),
  Color(0xFF34D399),
  Color(0xFFFB7185),
];

Color _stationFill(int index, int total, {required bool done, required bool current, required bool locked}) {
  if (done) return const Color(0xFF10B981);
  if (current) return const Color(0xFF38BDF8);
  if (locked) return const Color(0xFF64748B);
  if (total <= 1 || index == 0) return const Color(0xFFFACC15);
  if (index == total - 1) return const Color(0xFF10B981);
  if (index == total ~/ 2) return const Color(0xFFF43F5E);
  return _stationColors[index % _stationColors.length];
}

String _shortLabel(String text) {
  final s = text.trim();
  if (s.length <= 9) return s;
  return '${s.substring(0, 8)}…';
}

/// Weekly kinematic-park map. Station taps expand the name. The fox opens the
/// current stop — same rules as the Mini App.
class StudyPlanWeekMap extends StatefulWidget {
  const StudyPlanWeekMap({
    super.key,
    required this.topics,
    required this.cursor,
    required this.onOpenTopic,
    this.foxFrom,
    this.foxTo,
    this.onFoxRunDone,
  });

  final List<StudyPlanTopic> topics;
  final int cursor;
  final void Function(StudyPlanTopic topic) onOpenTopic;
  final int? foxFrom;
  final int? foxTo;
  final VoidCallback? onFoxRunDone;

  @override
  State<StudyPlanWeekMap> createState() => _StudyPlanWeekMapState();
}

class _StudyPlanWeekMapState extends State<StudyPlanWeekMap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hop;
  int? _selected;
  final _foxKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _hop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _hop.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onFoxRunDone?.call();
      }
    });
    if (widget.foxFrom != null && widget.foxTo != null) {
      _hop.forward(from: 0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollFox());
  }

  @override
  void didUpdateWidget(covariant StudyPlanWeekMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.foxFrom != null &&
        widget.foxTo != null &&
        (widget.foxFrom != oldWidget.foxFrom || widget.foxTo != oldWidget.foxTo)) {
      _hop.forward(from: 0);
    }
    if (widget.cursor != oldWidget.cursor) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollFox());
    }
  }

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  void _scrollFox() {
    final ctx = _foxKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.38,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  int get _foxIndex {
    final n = widget.topics.length;
    if (n == 0) return 0;
    if (widget.cursor >= n) return n - 1;
    return widget.cursor;
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.topics.length;
    final points = studyPlanStationPoints(n);
    final weekDone = n > 0 && widget.cursor >= n;

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: AspectRatio(
            aspectRatio: 450 / 1180,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = constraints.maxWidth / 450;
                return AnimatedBuilder(
                  animation: _hop,
                  builder: (context, _) {
                    final fox = _foxOffset(points);
                    return Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        CustomPaint(
                          size: Size(constraints.maxWidth, constraints.maxHeight),
                          painter: _ParkPainter(scale: scale),
                        ),
                        for (var i = 0; i < n; i++)
                          _station(i, points[i], scale, n),
                        if (n > 0) _fox(fox, scale),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          weekDone
              ? 'Week complete — revisit any stop you like.'
              : 'Tap a terminal to see the full topic name.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 10, color: VlColors.hint),
        ),
      ],
    );
  }

  Offset _foxOffset(List<Offset> points) {
    if (points.isEmpty) return _pathDStart;
    final from = widget.foxFrom;
    final to = widget.foxTo;
    if (from != null && to != null && _hop.isAnimating) {
      final a = points[from.clamp(0, points.length - 1)];
      final b = points[to.clamp(0, points.length - 1)];
      final t = Curves.easeOutBack.transform(_hop.value.clamp(0.0, 1.0));
      return Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t);
    }
    return points[_foxIndex.clamp(0, points.length - 1)];
  }

  Widget _station(int index, Offset point, double scale, int total) {
    final topic = widget.topics[index];
    final done = index < widget.cursor;
    final current = index == widget.cursor;
    final locked = index > widget.cursor;
    final selected = _selected == index;
    final fill = _stationFill(
      index,
      total,
      done: done,
      current: current,
      locked: locked,
    );
    final label = selected ? topic.displayTitle : _shortLabel(topic.displayTitle);
    final left = point.dx * scale;
    final top = point.dy * scale;
    final chipOnRight = point.dx < 225;

    return Positioned(
      left: left - 22,
      top: top - 22,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          setState(() => _selected = selected ? null : index);
        },
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (selected || current)
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF34D399), width: 3),
                  ),
                ),
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: fill,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: locked
                    ? const Icon(Icons.lock, size: 12, color: Colors.white)
                    : Text(
                        done ? '✓' : '${index + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
              Positioned(
                left: chipOnRight ? 36 : null,
                right: chipOnRight ? null : 36,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: selected ? 160 : 78),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: selected ? 4 : 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xF60F172A),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: selected
                            ? const Color(0xB334D399)
                            : Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Text(
                      label,
                      maxLines: selected ? 3 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: const Color(0xFFF8FAFC),
                        fontSize: selected ? 10 : 8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fox(Offset point, double scale) {
    final topic = widget.topics[_foxIndex];
    return Positioned(
      key: _foxKey,
      left: point.dx * scale - 22,
      top: point.dy * scale - 28,
      child: GestureDetector(
        onTap: () {
          if (topic.isExam) return;
          HapticFeedback.mediumImpact();
          widget.onOpenTopic(topic);
        },
        child: const SizedBox(
          width: 44,
          height: 44,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x8834D399),
                  blurRadius: 12,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Center(child: Text('🦊', style: TextStyle(fontSize: 26))),
          ),
        ),
      ),
    );
  }
}

class _ParkPainter extends CustomPainter {
  _ParkPainter({required this.scale});

  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF2E1065), Color(0xFFBE185D), Color(0xFF4C1D95)],
        stops: [0, 0.5, 1],
      ).createShader(rect);
    canvas.drawRect(rect, bg);

    canvas.save();
    canvas.scale(scale);

    final building = Paint()..color = const Color(0xFF1E1B4B).withValues(alpha: 0.6);
    canvas.drawRect(const Rect.fromLTWH(20, 100, 45, 150), building);
    canvas.drawRect(
      const Rect.fromLTWH(75, 60, 55, 190),
      Paint()..color = const Color(0xFF312E81).withValues(alpha: 0.6),
    );
    canvas.drawRect(
      const Rect.fromLTWH(340, 80, 50, 170),
      Paint()..color = const Color(0xFF2E1065).withValues(alpha: 0.6),
    );
    canvas.drawRect(const Rect.fromLTWH(400, 130, 35, 120), building);

    final rail = Paint()
      ..color = const Color(0xFFF43F5E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(-50, 650)
        ..cubicTo(100, 450, 350, 750, 500, 550),
      rail,
    );

    final walk = studyPlanBoardwalkPath();
    canvas.drawPath(
      walk,
      Paint()
        ..color = const Color(0xFF78350F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 36
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      walk,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFCD34D), Color(0xFFFBBF24)],
        ).createShader(const Rect.fromLTWH(0, 0, 450, 1180))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 28
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ParkPainter oldDelegate) => oldDelegate.scale != scale;
}
