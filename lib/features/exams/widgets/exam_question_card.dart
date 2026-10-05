import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';
import '../../../models/question.dart';
import '../../study/widgets/md_latex_text.dart';

/// Mirrors TMA `ExamQuestion.jsx` — select only, no reveal / explanation.
class ExamQuestionCard extends StatelessWidget {
  const ExamQuestionCard({
    super.key,
    required this.question,
    required this.onSelect,
    this.selectedIndex,
    this.disabled = false,
  });

  final VlQuestion question;
  final int? selectedIndex;
  final bool disabled;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: VlColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (question.topic.isNotEmpty)
                Text(
                  question.topic.toUpperCase(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: VlColors.hint,
                    letterSpacing: 1.2,
                  ),
                ),
              if (question.topic.isNotEmpty) const SizedBox(height: 8),
              MdLatexText(
                question.question,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: VlColors.text,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < question.options.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _ExamOption(
            index: i,
            label: question.options[i],
            selected: selectedIndex == i,
            disabled: disabled,
            onTap: () => onSelect(i),
          ),
        ],
      ],
    );
  }
}

class _ExamOption extends StatelessWidget {
  const _ExamOption({
    required this.index,
    required this.label,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final int index;
  final String label;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: selected ? VlColors.accentBlue : VlColors.text,
    );
    return Material(
      color: selected
          ? VlColors.accentBlue.withValues(alpha: 0.15)
          : VlColors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: disabled ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? VlColors.accentBlue.withValues(alpha: 0.5)
                  : Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? VlColors.accentBlue
                      : Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  optionLetters[index],
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : VlColors.hint,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: MdLatexText(label, style: style, inline: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
