import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';

/// Mirrors TMA `PackLoadingOverlay.jsx` (study variant).
class PackLoadingOverlay extends StatelessWidget {
  const PackLoadingOverlay({super.key, this.label = 'Practice pack'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.72),
        child: Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 32),
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            decoration: BoxDecoration(
              color: VlColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: VlColors.borderStrong),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 36,
                  height: 36,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: VlColors.accentGreen,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Loading pack',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: VlColors.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: VlColors.hint,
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
