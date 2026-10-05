import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../models/app_tab.dart';
import '../../state/app_controller.dart';
import '../../widgets/vl_press_scale.dart';

/// Glass bottom nav with green active indicator — mirrors TMA BottomNav.
class VlBottomNav extends ConsumerWidget {
  const VlBottomNav({super.key});

  static const _tabs = AppTab.values;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    if (app.hideBottomNav) {
      return const SizedBox.shrink();
    }

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Material(
          color: VlColors.secondaryBg.withValues(alpha: 0.85),
          child: SafeArea(
            top: false,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                ),
              ),
              child: SizedBox(
                height: 64,
                child: Row(
                  children: [
                    for (final tab in _tabs)
                      Expanded(
                        child: _NavItem(
                          tab: tab,
                          active: app.activeTab == tab,
                          vaultBadge: tab == AppTab.study
                              ? app.vault.length
                              : 0,
                          onTap: () {
                            if (app.activeTab == tab) return;
                            HapticFeedback.selectionClick();
                            ref.read(appControllerProvider).setActiveTab(tab);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.active,
    required this.onTap,
    this.vaultBadge = 0,
  });

  final AppTab tab;
  final bool active;
  final VoidCallback onTap;
  final int vaultBadge;

  @override
  Widget build(BuildContext context) {
    final color = active
        ? VlColors.accentGreen
        : VlColors.hint.withValues(alpha: 0.70);

    return VlPressScale(
      enabled: !active,
      scale: 0.94,
      haptic: false,
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 2,
              width: active ? 28 : 0,
              margin: const EdgeInsets.only(top: 0, bottom: 4),
              decoration: BoxDecoration(
                color: VlColors.accentGreen,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        active ? tab.activeIcon : tab.icon,
                        size: 22,
                        color: color,
                      ),
                      if (vaultBadge > 0)
                        Positioned(
                          right: -8,
                          top: -4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: VlColors.accentRed,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              vaultBadge > 9 ? '9+' : '$vaultBadge',
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      tab.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: color,
                      ),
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
