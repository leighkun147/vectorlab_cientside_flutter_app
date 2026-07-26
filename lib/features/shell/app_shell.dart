import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../models/app_tab.dart';
import '../../state/app_controller.dart';
import '../../widgets/toast_overlay.dart';
import '../community/community_tab.dart';
import '../exams/exams_tab.dart';
import '../leaderboard/leaderboard_tab.dart';
import '../onboarding/onboarding_flow.dart';
import '../profile/profile_tab.dart';
import '../study/study_tab.dart';
import 'vl_bottom_nav.dart';

/// Mirrors TMA `App.jsx` shell: header + tab body + bottom nav + toast.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final name =
        app.userProfile.name.isEmpty ? 'Student' : app.userProfile.name;

    // Plain Column shell (no Positioned glass overlay). Toast/onboarding sit
    // in a light Stack that does not cover the nav with BackdropFilter.
    return Scaffold(
      backgroundColor: VlColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: VlColors.background,
            child: Column(
              children: [
                if (!app.hideHeader)
                  _AppHeader(
                    name: name,
                    streak: app.userProfile.streak,
                  ),
                Expanded(
                  child: ColoredBox(
                    color: VlColors.background,
                    child: _TabBody(tab: app.activeTab),
                  ),
                ),
                if (!app.hideBottomNav) const VlBottomNav(),
              ],
            ),
          ),
          const ToastOverlay(),
          const OnboardingFlow(),
        ],
      ),
    );
  }
}

class _TabBody extends ConsumerWidget {
  const _TabBody({required this.tab});

  final AppTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (tab) {
      AppTab.study => const StudyTab(),
      AppTab.community => const CommunityTab(),
      AppTab.leaderboard => const LeaderboardTab(),
      AppTab.exams => const ExamsTab(),
      AppTab.profile => const ProfileTab(),
    };
  }
}

class _AppHeader extends StatelessWidget {
  const _AppHeader({required this.name, required this.streak});

  final String name;
  final int streak;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VlColors.secondaryBg,
      child: SafeArea(
        bottom: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: VlColors.border),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Welcome back, $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: VlColors.text,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: VlColors.accentGreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Icon(
                  Icons.wifi,
                  size: 12,
                  color: VlColors.accentGreen,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: VlColors.accentOrange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.local_fire_department,
                      size: 14,
                      color: VlColors.accentOrange,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$streak',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: VlColors.accentOrange,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
