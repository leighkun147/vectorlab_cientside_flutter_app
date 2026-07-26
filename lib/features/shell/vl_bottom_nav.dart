import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../models/app_tab.dart';
import '../../state/app_controller.dart';

class VlBottomNav extends ConsumerWidget {
  const VlBottomNav({super.key});

  static const _tabs = AppTab.values;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final hidden = app.hideBottomNav;

    return AnimatedSlide(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      offset: hidden ? const Offset(0, 1.2) : Offset.zero,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: hidden ? 0 : 1,
        child: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xD9121214), // glass ~85% of #121214
                border: const Border(
                  top: BorderSide(color: VlColors.borderStrong),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  height: 64,
                  child: Row(
                    children: [
                      for (final tab in _tabs)
                        Expanded(
                          child: _NavItem(
                            tab: tab,
                            active: app.activeTab == tab,
                            vaultBadge:
                                tab == AppTab.study ? app.vault.length : 0,
                            onTap: () => ref
                                .read(appControllerProvider)
                                .setActiveTab(tab),
                          ),
                        ),
                    ],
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
    final color = active ? VlColors.accentGreen : VlColors.hint.withValues(alpha: 0.7);

    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (active)
            Container(
              width: 24,
              height: 2,
              margin: const EdgeInsets.only(bottom: 4),
              decoration: BoxDecoration(
                color: VlColors.accentGreen,
                borderRadius: BorderRadius.circular(99),
              ),
            )
          else
            const SizedBox(height: 6),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                active ? tab.activeIcon : tab.icon,
                size: 20,
                color: color,
              ),
              if (vaultBadge > 0)
                Positioned(
                  top: -6,
                  right: -10,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 14),
                    height: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: VlColors.accentRed,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '$vaultBadge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            tab.label,
            style: TextStyle(
              fontSize: 10,
              letterSpacing: 0.2,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
