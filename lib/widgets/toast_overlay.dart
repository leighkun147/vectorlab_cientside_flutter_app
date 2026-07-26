import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';

class ToastOverlay extends ConsumerWidget {
  const ToastOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toast = ref.watch(appControllerProvider).toast;
    if (toast == null) return const SizedBox.shrink();

    final Color bg;
    switch (toast.type) {
      case ToastType.error:
        bg = VlColors.accentRed;
      case ToastType.info:
        bg = VlColors.accentBlue;
      case ToastType.success:
        bg = VlColors.accentGreen;
    }

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => ref.read(appControllerProvider).dismissToast(),
              borderRadius: BorderRadius.circular(12),
              child: Ink(
                decoration: BoxDecoration(
                  color: bg.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(12),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Text(
                  toast.message,
                  style: TextStyle(
                    color: toast.type == ToastType.success
                        ? Colors.black
                        : Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
