import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';
import '../../../models/question.dart';

/// Mirrors TMA `PracticeQuestion.jsx`.
class PracticeQuestion extends StatelessWidget {
  const PracticeQuestion({
    super.key,
    required this.question,
    required this.onSelect,
    this.selectedIndex,
    this.isLocked = false,
    this.showExplanation = true,
    this.canSave = false,
    this.isSaved = false,
    this.onSave,
  });

  final VlQuestion question;
  final int? selectedIndex;
  final bool isLocked;
  final ValueChanged<int> onSelect;
  final bool showExplanation;
  final bool canSave;
  final bool isSaved;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final correctIndex = question.correctAnswerIndex;
    final topic = question.topic;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: VlColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: VlColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: topic.isEmpty
                        ? const SizedBox.shrink()
                        : Text(
                            topic,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: VlColors.hint,
                              letterSpacing: 0.3,
                            ),
                          ),
                  ),
                  if (onSave != null)
                    GestureDetector(
                      onTap: onSave,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isSaved
                              ? VlColors.accentBlue.withValues(alpha: 0.15)
                              : Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSaved
                                ? VlColors.accentBlue.withValues(alpha: 0.3)
                                : Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isSaved ? Icons.bookmark : Icons.bookmark_border,
                              size: 12,
                              color: isSaved
                                  ? VlColors.accentBlue
                                  : VlColors.text,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isSaved
                                  ? 'Saved'
                                  : (canSave ? 'Save' : 'Pro'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isSaved
                                    ? VlColors.accentBlue
                                    : VlColors.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                question.question,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: VlColors.text,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < question.options.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _OptionTile(
            index: i,
            label: question.options[i],
            selectedIndex: selectedIndex,
            correctIndex: correctIndex,
            isLocked: isLocked,
            onTap: () => onSelect(i),
          ),
        ],
        if (showExplanation && isLocked) ...[
          const SizedBox(height: 16),
          _ExplanationBanner(
            correct: selectedIndex == correctIndex,
            explanation: question.explanation,
          ),
        ],
      ],
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.index,
    required this.label,
    required this.selectedIndex,
    required this.correctIndex,
    required this.isLocked,
    required this.onTap,
  });

  final int index;
  final String label;
  final int? selectedIndex;
  final int correctIndex;
  final bool isLocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isSelected = selectedIndex == index;
    final showCorrect = isLocked && index == correctIndex;
    final showWrong = isLocked && isSelected && index != correctIndex;

    Color bg = VlColors.card;
    Color border = Colors.white.withValues(alpha: 0.08);
    Color text = VlColors.text;
    Color badgeBg = Colors.white.withValues(alpha: 0.06);
    Color badgeFg = VlColors.hint;
    FontWeight weight = FontWeight.w500;

    if (showCorrect) {
      bg = VlColors.accentGreen;
      border = VlColors.accentGreen;
      text = Colors.black;
      badgeBg = Colors.black.withValues(alpha: 0.15);
      badgeFg = Colors.black;
      weight = FontWeight.w600;
    } else if (showWrong) {
      bg = VlColors.accentRed.withValues(alpha: 0.1);
      border = VlColors.accentRed.withValues(alpha: 0.4);
      text = VlColors.accentRed;
      badgeBg = VlColors.accentRed.withValues(alpha: 0.2);
      badgeFg = VlColors.accentRed;
    } else if (isSelected && !isLocked) {
      bg = VlColors.accentGreen.withValues(alpha: 0.1);
      border = VlColors.accentGreen.withValues(alpha: 0.4);
      text = VlColors.accentGreen;
      badgeBg = VlColors.accentGreen;
      badgeFg = Colors.black;
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: isLocked ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  optionLetters[index],
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: badgeFg,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: weight,
                    color: text,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExplanationBanner extends StatelessWidget {
  const _ExplanationBanner({
    required this.correct,
    required this.explanation,
  });

  final bool correct;
  final String explanation;

  @override
  Widget build(BuildContext context) {
    final accent = correct ? VlColors.accentGreen : VlColors.accentRed;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            correct ? 'Correct · +10 XP' : 'Incorrect',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
          if (explanation.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              explanation,
              style: const TextStyle(
                fontSize: 12,
                color: VlColors.hint,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
