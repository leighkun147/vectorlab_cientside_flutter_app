import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';

/// Mirrors TMA `PackLoadingOverlay.jsx` (study + exams variants).
class PackLoadingOverlay extends StatelessWidget {
  const PackLoadingOverlay({
    super.key,
    this.label = 'Practice pack',
    this.examsVariant = false,
  });

  final String label;
  final bool examsVariant;

  @override
  Widget build(BuildContext context) {
    final accent = examsVariant ? VlColors.accentPurple : VlColors.accentGreen;
    return Positioned.fill(
      child: ColoredBox(
        color: VlColors.background.withValues(alpha: 0.80),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 260),
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: VlColors.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    examsVariant
                        ? Icons.assignment_outlined
                        : Icons.menu_book_outlined,
                    color: accent,
                    size: 22,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  examsVariant ? 'Loading exam' : 'Loading pack',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: VlColors.text,
                  ),
                ),
                if (label.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: accent,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  examsVariant
                      ? 'Preparing your exam bundle'
                      : 'Preparing your practice pack',
                  style: const TextStyle(fontSize: 11, color: VlColors.hint),
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    backgroundColor: Colors.white.withValues(alpha: 0.06),
                    color: accent,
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
