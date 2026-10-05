import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';
import '../../../data/topic_progress.dart';
import '../../../models/study_models.dart';

/// Mirrors TMA `ChapterGrid.jsx`.
class ChapterGrid extends StatelessWidget {
  const ChapterGrid({
    super.key,
    required this.chapters,
    required this.onSelect,
    this.accent,
    this.completedByChapter = const {},
  });

  final List<ChapterUnit> chapters;
  final ValueChanged<ChapterUnit> onSelect;
  final Color? accent;
  final Map<String, Set<String>> completedByChapter;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: chapters.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.15,
      ),
      itemBuilder: (context, i) {
        final chapter = chapters[i];
        final ordered = orderedLearnLabels(chapter.topicNodes);
        final topicCount =
            ordered.isNotEmpty ? ordered.length : chapter.topics.length;
        final done = completedByChapter[chapter.title] ?? const <String>{};
        final doneCount = ordered.where(done.contains).length;
        final tint = accent ?? VlColors.hint;

        return Material(
          color: VlColors.card,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onSelect(chapter),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
              ),
              child: Stack(
                children: [
                  if (doneCount > 0)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                        ),
                        child: Text(
                          '$doneCount/${ordered.isEmpty ? topicCount : ordered.length}',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: VlColors.accentGreen,
                          ),
                        ),
                      ),
                    ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: tint.withValues(alpha: 0.22)),
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: tint,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        chapter.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: VlColors.text,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$topicCount ${topicCount == 1 ? 'topic' : 'topics'}'
                        '${doneCount > 0 ? ' · $doneCount done' : ''}',
                        style: const TextStyle(
                          fontSize: 10,
                          color: VlColors.hint,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
