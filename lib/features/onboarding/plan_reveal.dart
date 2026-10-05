import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/exams_catalog_repository.dart';

class _Beat {
  const _Beat(this.asset, this.title, this.line);
  final String asset;
  final String title;
  final String line;
}

List<_Beat> _beatsFor(int grade, String? stream) {
  final normalized = normalizeStudyStream(stream);
  final streamTitle = normalized == 'social'
      ? 'Social science'
      : normalized == 'natural'
      ? 'Natural science'
      : 'Your subjects';
  final subjects = normalized == 'social'
      ? 'History, geography, and economics, plus math and English.'
      : normalized == 'natural'
      ? 'Physics, chemistry, and biology, plus math and English.'
      : 'The subjects for grade $grade.';
  return [
    _Beat(
      'assets/emoji/plan-reveal/01-grade.webp',
      'Grade $grade',
      'Your year is locked in.',
    ),
    _Beat(
      'assets/emoji/plan-reveal/02-subjects.webp',
      streamTitle,
      subjects,
    ),
    _Beat(
      'assets/emoji/plan-reveal/03-organize.webp',
      'Organizing',
      'Putting the weeks in order.',
    ),
    _Beat(
      'assets/emoji/plan-reveal/04-english.webp',
      'English',
      'English stays in the plan every week.',
    ),
    _Beat(
      'assets/emoji/plan-reveal/05-week.webp',
      'This week',
      'The first week is ready for you.',
    ),
    _Beat(
      'assets/emoji/plan-reveal/06-exams.webp',
      'Exams',
      isStreamGrade(grade) && normalized != 'default'
          ? 'Exams follow your $streamTitle list.'
          : 'Exams follow the same subjects.',
    ),
    _Beat(
      'assets/emoji/plan-reveal/07-review.webp',
      'Review',
      'Reviews land on what you miss.',
    ),
    _Beat(
      'assets/emoji/plan-reveal/08-ready.webp',
      'Ready',
      'Your plan is ready.',
    ),
  ];
}

/// Short sequence after onboarding: the plan is built for this grade and stream.
class PlanRevealSequence extends StatefulWidget {
  const PlanRevealSequence({
    super.key,
    required this.grade,
    required this.stream,
    required this.onDone,
  });

  final int grade;
  final String? stream;
  final VoidCallback onDone;

  @override
  State<PlanRevealSequence> createState() => _PlanRevealSequenceState();
}

class _PlanRevealSequenceState extends State<PlanRevealSequence> {
  late final List<_Beat> _beats = _beatsFor(widget.grade, widget.stream);
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  void _arm() {
    _timer?.cancel();
    if (_index >= _beats.length - 1) return;
    _timer = Timer(const Duration(milliseconds: 1150), () {
      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() => _index += 1);
      _arm();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final beat = _beats[_index];
    final last = _index == _beats.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeIn,
          child: Column(
            key: ValueKey(beat.asset),
            children: [
              Image.asset(
                beat.asset,
                height: 148,
                fit: BoxFit.contain,
                gaplessPlayback: true,
              ),
              const SizedBox(height: 22),
              Text(
                beat.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: VlColors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                beat.line,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: VlColors.hint,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _beats.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _index ? 16 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _index
                      ? VlColors.accentGreen
                      : VlColors.hint.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
          ],
        ),
        const Spacer(),
        AnimatedOpacity(
          opacity: last ? 1 : 0,
          duration: const Duration(milliseconds: 220),
          child: FilledButton(
            onPressed: last ? widget.onDone : null,
            style: FilledButton.styleFrom(
              backgroundColor: VlColors.accentGreen,
              foregroundColor: Colors.black,
              disabledBackgroundColor: Colors.transparent,
              disabledForegroundColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            child: const Text('Start studying'),
          ),
        ),
      ],
    );
  }
}
