import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';

/// Mirrors TMA `GradeCarousel.jsx` — green selected pill, no Material ChoiceChip chrome.
class GradeCarousel extends StatelessWidget {
  const GradeCarousel({
    super.key,
    required this.grades,
    required this.selected,
    required this.onSelect,
  });

  final List<int> grades;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Color(0x0FFFFFFF)), // white ~6%
        ),
      ),
      child: SizedBox(
        height: 48,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12),
          itemCount: grades.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final grade = grades[index];
            final isSelected = grade == selected;
            return Material(
              color: isSelected ? VlColors.accentGreen : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                onTap: () => onSelect(grade),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected
                          ? VlColors.accentGreen
                          : Colors.transparent,
                    ),
                  ),
                  child: Text(
                    'Grade $grade',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected ? Colors.black : VlColors.hint,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
