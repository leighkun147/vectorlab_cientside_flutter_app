import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';
import '../../../models/question.dart';
import '../../study/widgets/md_latex_text.dart';

/// One question per page. Swipe left/right like TMA `ExamReviewPager`.
class ExamReviewPager extends StatefulWidget {
  const ExamReviewPager({
    super.key,
    required this.questions,
    required this.answers,
    required this.onClose,
    this.closeLabel = 'Back to Exams',
  });

  final List<VlQuestion> questions;
  final Map<int, int> answers;
  final VoidCallback onClose;
  final String closeLabel;

  @override
  State<ExamReviewPager> createState() => _ExamReviewPagerState();
}

class _ExamReviewPagerState extends State<ExamReviewPager> {
  late final PageController _pages = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int next) {
    if (next < 0 || next >= widget.questions.length || next == _index) return;
    _pages.animateToPage(
      next,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.questions.length;
    var correct = 0;
    for (var i = 0; i < total; i++) {
      final sel = widget.answers[i];
      if (sel != null && sel == widget.questions[i].correctAnswerIndex) {
        correct++;
      }
    }
    final accuracy = total > 0 ? ((correct / total) * 100).round() : 0;

    return ColoredBox(
      color: VlColors.background,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    decoration: BoxDecoration(
                      color: VlColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 40),
                          child: Column(
                          children: [
                            const Text(
                              'Exam complete',
                              style: TextStyle(
                                fontSize: 11,
                                color: VlColors.hint,
                              ),
                            ),
                            Text(
                              '$accuracy%',
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                color: VlColors.accentGreen,
                              ),
                            ),
                            Text(
                              '$correct/$total correct',
                              style: const TextStyle(
                                fontSize: 12,
                                color: VlColors.hint,
                              ),
                            ),
                          ],
                        ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          child: TextButton(
                            onPressed: widget.onClose,
                            style: TextButton.styleFrom(
                              foregroundColor: VlColors.hint,
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(44, 28),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Done',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Swipe for next',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: VlColors.hint),
                        ),
                      ),
                      Text(
                        '${_index + 1} / $total',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: VlColors.text,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      value: total == 0 ? 0 : (_index + 1) / total,
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                      color: VlColors.accentGreen.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: total == 0
                  ? const Center(
                      child: Text(
                        'No questions to review',
                        style: TextStyle(color: VlColors.hint),
                      ),
                    )
                  : PageView.builder(
                      controller: _pages,
                      itemCount: total,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (context, i) {
                        return _ReviewPage(
                          question: widget.questions[i],
                          selected: widget.answers[i],
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  if (_index > 0) ...[
                    Expanded(
                      child: _NavButton(
                        label: '← Prev',
                        filled: false,
                        onTap: () => _go(_index - 1),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: _NavButton(
                      label: _index < total - 1 ? 'Next →' : widget.closeLabel,
                      filled: true,
                      green: _index >= total - 1,
                      onTap: _index < total - 1
                          ? () => _go(_index + 1)
                          : widget.onClose,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewPage extends StatelessWidget {
  const _ReviewPage({required this.question, required this.selected});

  final VlQuestion question;
  final int? selected;

  @override
  Widget build(BuildContext context) {
    final correctIdx = question.correctAnswerIndex;
    final unanswered = selected == null;
    final ok = !unanswered && selected == correctIdx;
    final tone = ok ? VlColors.accentGreen : VlColors.accentRed;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tone.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tone.withValues(alpha: 0.20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    ok ? Icons.check_circle : Icons.cancel,
                    size: 16,
                    color: tone,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: MdLatexText(
                      question.question,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: VlColors.text,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
              if (unanswered) ...[
                const SizedBox(height: 8),
                const Text(
                  'Not answered',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: VlColors.accentOrange,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              for (var i = 0; i < question.options.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                _OptionLine(
                  letter: i < optionLetters.length ? optionLetters[i] : '?',
                  label: question.options[i],
                  picked: selected == i,
                  right: i == correctIdx,
                ),
              ],
              if (question.explanation.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Explanation',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: VlColors.hint,
                  ),
                ),
                const SizedBox(height: 6),
                MdLatexText(
                  question.explanation,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: VlColors.text,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _OptionLine extends StatelessWidget {
  const _OptionLine({
    required this.letter,
    required this.label,
    required this.picked,
    required this.right,
  });

  final String letter;
  final String label;
  final bool picked;
  final bool right;

  @override
  Widget build(BuildContext context) {
    final Color fg;
    final Color border;
    final Color bg;
    if (right) {
      fg = VlColors.accentGreen;
      border = VlColors.accentGreen.withValues(alpha: 0.35);
      bg = VlColors.accentGreen.withValues(alpha: 0.12);
    } else if (picked) {
      fg = VlColors.accentRed;
      border = VlColors.accentRed.withValues(alpha: 0.30);
      bg = VlColors.accentRed.withValues(alpha: 0.10);
    } else {
      fg = VlColors.hint;
      border = Colors.white.withValues(alpha: 0.06);
      bg = Colors.transparent;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              letter,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: MdLatexText(
              label,
              inline: true,
              style: TextStyle(fontSize: 13, height: 1.35, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.label,
    required this.filled,
    required this.onTap,
    this.green = false,
  });

  final String label;
  final bool filled;
  final bool green;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = !filled
        ? Colors.white.withValues(alpha: 0.10)
        : (green ? VlColors.accentGreen : VlColors.accentBlue);
    final fg = green ? Colors.black : VlColors.text;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: filled && !green ? Colors.white : fg,
            ),
          ),
        ),
      ),
    );
  }
}
