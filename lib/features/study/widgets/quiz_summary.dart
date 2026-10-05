import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/vl_colors.dart';
import '../../../state/app_controller.dart';

/// Mirrors TMA StudyTab quiz summary ring + stats.
class QuizSummary extends ConsumerWidget {
  const QuizSummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final total = app.quizSessionLength > 0
        ? app.quizSessionLength
        : (app.sessionAnswerLog.isNotEmpty
            ? app.sessionAnswerLog.length
            : app.quizQuestions.length);
    final accuracy =
        total > 0 ? ((app.quizCorrectCount / total) * 100).round() : 0;
    final avgSpeed =
        total > 0 ? (app.quizTotalTime / total).toStringAsFixed(1) : '0';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: VlColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            children: [
              SizedBox(
                width: 112,
                height: 112,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: accuracy / 100),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) {
                    return CustomPaint(
                      painter: _RingPainter(progress: value),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$accuracy%',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
                                color: VlColors.accentGreen,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const Text(
                              'Accuracy',
                              style: TextStyle(
                                fontSize: 10,
                                color: VlColors.hint,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Study session complete',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: VlColors.text,
                ),
              ),
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(
                  style: const TextStyle(fontSize: 13, color: VlColors.hint),
                  children: [
                    const TextSpan(text: 'You earned '),
                    TextSpan(
                      text: '+${app.quizScore} XP',
                      style: const TextStyle(
                        color: VlColors.accentGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Divider(color: VlColors.border, height: 1),
              const SizedBox(height: 16),
              Row(
                children: [
                  _Stat(value: '${app.quizCorrectCount}', label: 'Correct', color: VlColors.accentGreen),
                  _Stat(value: '${app.quizWrongCount}', label: 'Wrong', color: VlColors.accentRed),
                  _Stat(value: '${avgSpeed}s', label: 'Avg speed', color: VlColors.text),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () {
              final ctrl = ref.read(appControllerProvider);
              ctrl.dismissPlanSession();
              ctrl.endQuiz();
              ctrl.showToast('Ready for another session');
            },
            style: FilledButton.styleFrom(
              backgroundColor: VlColors.accentGreen,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Back to Study'),
          ),
        ),
        if (app.studySessionFromPlan) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () =>
                  ref.read(appControllerProvider).returnToStudyPlan(),
              icon: const Icon(Icons.map_outlined, size: 16),
              label: const Text('Back to plans'),
              style: OutlinedButton.styleFrom(
                foregroundColor: VlColors.text,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 10, color: VlColors.hint),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 4;
    final track = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8;
    final arc = Paint()
      ..color = VlColors.accentGreen
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, track);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
