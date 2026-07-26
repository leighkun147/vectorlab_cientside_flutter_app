import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';
import '../../../data/subject_meta.dart';
import '../../../models/study_models.dart';

class SubjectGrid extends StatelessWidget {
  const SubjectGrid({
    super.key,
    required this.subjects,
    required this.onSelect,
  });

  final List<SubjectInfo> subjects;
  final ValueChanged<SubjectInfo> onSelect;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: subjects.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        // TMA: min-h-[132px] cards, 2-col grid gap-2.5
        mainAxisExtent: 132,
      ),
      itemBuilder: (context, index) {
        final subject = subjects[index];
        final meta = SubjectMetaCatalog.of(subject.key);
        return Material(
          color: VlColors.card,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () => onSelect(subject),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: VlColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: meta.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: meta.accent.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Icon(meta.icon, size: 18, color: meta.accent),
                  ),
                  const Spacer(),
                  Text(
                    meta.label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: VlColors.text,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${subject.chapterCount} ${subject.chapterCount == 1 ? 'unit' : 'units'}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: VlColors.hint,
                    ),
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
