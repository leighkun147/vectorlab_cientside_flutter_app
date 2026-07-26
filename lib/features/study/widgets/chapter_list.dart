import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';
import '../../../models/study_models.dart';

class ChapterList extends StatelessWidget {
  const ChapterList({
    super.key,
    required this.units,
    required this.onTopicTap,
  });

  final List<ChapterUnit> units;
  final ValueChanged<String> onTopicTap;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: units.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final unit = units[index];
        return Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 12),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            backgroundColor: VlColors.card,
            collapsedBackgroundColor: VlColors.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: VlColors.border),
            ),
            collapsedShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: VlColors.border),
            ),
            title: Text(
              unit.title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: VlColors.text,
              ),
            ),
            subtitle: Text(
              '${unit.topics.length} topics',
              style: const TextStyle(fontSize: 11, color: VlColors.hint),
            ),
            iconColor: VlColors.hint,
            collapsedIconColor: VlColors.hint,
            children: [
              for (final topic in unit.topics)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    topic,
                    style: const TextStyle(
                      fontSize: 12,
                      color: VlColors.text,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.play_circle_outline,
                    size: 18,
                    color: VlColors.accentGreen,
                  ),
                  onTap: () => onTopicTap(topic),
                ),
            ],
          ),
        );
      },
    );
  }
}
