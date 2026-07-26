import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';
import '../../../models/study_models.dart';

/// Mirrors TMA `ChapterAccordion.jsx` (exact interaction + look).
class ChapterAccordion extends StatefulWidget {
  const ChapterAccordion({
    super.key,
    required this.units,
    required this.onPracticeTopic,
    this.loadingTopic,
  });

  final List<ChapterUnit> units;
  final void Function(String chapter, String subchapter) onPracticeTopic;
  final String? loadingTopic;

  @override
  State<ChapterAccordion> createState() => _ChapterAccordionState();
}

class _ChapterAccordionState extends State<ChapterAccordion> {
  int? _expandedIndex;

  bool get _busy => widget.loadingTopic != null;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var idx = 0; idx < widget.units.length; idx++) ...[
          if (idx > 0) const SizedBox(height: 8),
          _ChapterCard(
            index: idx,
            unit: widget.units[idx],
            isOpen: _expandedIndex == idx,
            busy: _busy,
            loadingTopic: widget.loadingTopic,
            onHeaderTap: () {
              if (_busy) return;
              setState(() {
                _expandedIndex = _expandedIndex == idx ? null : idx;
              });
            },
            onTopicTap: (sub) {
              if (_busy) return;
              widget.onPracticeTopic(widget.units[idx].title, sub);
            },
          ),
        ],
      ],
    );
  }
}

class _ChapterCard extends StatelessWidget {
  const _ChapterCard({
    required this.index,
    required this.unit,
    required this.isOpen,
    required this.busy,
    required this.onHeaderTap,
    required this.onTopicTap,
    this.loadingTopic,
  });

  final int index;
  final ChapterUnit unit;
  final bool isOpen;
  final bool busy;
  final String? loadingTopic;
  final VoidCallback onHeaderTap;
  final ValueChanged<String> onTopicTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isOpen
              ? VlColors.accentGreen.withValues(alpha: 0.35)
              : VlColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: busy ? null : onHeaderTap,
            child: Opacity(
              opacity: busy ? 0.7 : 1,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isOpen
                            ? VlColors.accentGreen
                            : Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${index + 1}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isOpen ? Colors.black : VlColors.hint,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            unit.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: VlColors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${unit.topics.length} ${unit.topics.length == 1 ? 'topic' : 'topics'}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: VlColors.hint,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: isOpen ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.expand_more,
                        size: 18,
                        color: isOpen ? VlColors.accentGreen : VlColors.hint,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Column(
              children: [
                const Divider(height: 1, color: VlColors.border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                  child: Column(
                    children: [
                      for (final sub in unit.topics)
                        _TopicRow(
                          label: sub,
                          loading: loadingTopic == '${unit.title}::$sub',
                          dimmed: busy &&
                              loadingTopic != '${unit.title}::$sub',
                          onTap: () => onTopicTap(sub),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            crossFadeState:
                isOpen ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 220),
          ),
        ],
      ),
    );
  }
}

class _TopicRow extends StatelessWidget {
  const _TopicRow({
    required this.label,
    required this.loading,
    required this.dimmed,
    required this.onTap,
  });

  final String label;
  final bool loading;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: dimmed ? 0.4 : 1,
      child: Material(
        color: loading
            ? VlColors.accentGreen.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: dimmed ? null : onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                if (loading)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: VlColors.accentGreen,
                    ),
                  )
                else
                  Icon(
                    Icons.menu_book_outlined,
                    size: 14,
                    color: VlColors.hint.withValues(alpha: 0.7),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    loading ? 'Loading…' : label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          loading ? FontWeight.w500 : FontWeight.w400,
                      color: loading
                          ? VlColors.accentGreen
                          : VlColors.text.withValues(alpha: 0.85),
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
