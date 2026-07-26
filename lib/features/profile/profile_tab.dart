import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../state/app_controller.dart';
import 'account_settings_view.dart';

class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final profile = app.userProfile;
    final displayName =
        profile.name.isEmpty ? 'VectorLab Student' : profile.name;

    if (app.profileLibraryFocus) {
      return _MistakesLibrary(
        onBack: () =>
            ref.read(appControllerProvider).setProfileLibraryFocus(false),
      );
    }

    if (app.profileSettingsFocus) {
      return AccountSettingsView(
        onBack: () =>
            ref.read(appControllerProvider).setProfileSettingsFocus(false),
      );
    }

    final stats = [
      _Stat(
        icon: Icons.bolt,
        value: profile.xp.toString(),
        label: 'Total XP',
        color: VlColors.accentGreen,
      ),
      _Stat(
        icon: Icons.local_fire_department,
        value: '${profile.streak} Days',
        label: 'Current Streak',
        color: VlColors.accentOrange,
      ),
      _Stat(
        icon: Icons.track_changes,
        value: '${profile.accuracy}%',
        label: 'Accuracy',
        color: VlColors.accentBlue,
      ),
      _Stat(
        icon: Icons.toll_outlined,
        value: '${profile.creditsBalance}',
        label: 'Credits',
        color: VlColors.accentPurple,
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: VlColors.card,
              child: Text(
                displayName[0].toUpperCase(),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: VlColors.accentGreen,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: VlColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Grade ${profile.grade} · ${profile.tierLevel} · ${profile.sprints} sprints',
                    style: const TextStyle(fontSize: 12, color: VlColors.hint),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.55,
          children: [
            for (final s in stats)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: VlColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: VlColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(s.icon, color: s.color, size: 20),
                    const Spacer(),
                    Text(
                      s.value,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: s.color,
                      ),
                    ),
                    Text(
                      s.label,
                      style: const TextStyle(fontSize: 11, color: VlColors.hint),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (app.vault.isNotEmpty) ...[
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.report_gmailerrorred_outlined,
                color: VlColors.accentRed),
            title: Text(
              'Mistake Vault · ${app.vault.length}',
              style: const TextStyle(
                color: VlColors.text,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            trailing: const Icon(Icons.chevron_right, color: VlColors.hint),
            onTap: () =>
                ref.read(appControllerProvider).setProfileLibraryFocus(true),
          ),
        ],
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.person_add_alt_1_outlined,
              color: VlColors.accentGreen),
          title: const Text(
            'Complete profile',
            style: TextStyle(
              color: VlColors.text,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          trailing: const Icon(Icons.chevron_right, color: VlColors.hint),
          onTap: () => ref.read(appControllerProvider).startOnboarding(),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.settings_outlined, color: VlColors.hint),
          title: const Text(
            'Account settings',
            style: TextStyle(
              color: VlColors.text,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          trailing: const Icon(Icons.chevron_right, color: VlColors.hint),
          onTap: () =>
              ref.read(appControllerProvider).setProfileSettingsFocus(true),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.logout, color: VlColors.hint),
          title: Text(
            app.demoMode ? 'Exit demo' : 'Sign out',
            style: const TextStyle(
              color: VlColors.text,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          onTap: () => ref.read(appControllerProvider).signOut(),
        ),
      ],
    );
  }
}

class _MistakesLibrary extends ConsumerWidget {
  const _MistakesLibrary({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vault = ref.watch(appControllerProvider).vault;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        GestureDetector(
          onTap: onBack,
          child: const Row(
            children: [
              Icon(Icons.arrow_back, size: 16, color: VlColors.accentGreen),
              SizedBox(width: 8),
              Text(
                'Back to profile',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: VlColors.accentGreen,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Mistake Vault',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${vault.length} saved misses · last 50',
          style: const TextStyle(fontSize: 12, color: VlColors.hint),
        ),
        const SizedBox(height: 16),
        if (vault.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Text(
              'No mistakes yet. Wrong answers in Study land here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: VlColors.hint, fontSize: 13),
            ),
          )
        else
          for (final q in vault.reversed) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: VlColors.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: VlColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    q.topic,
                    style: const TextStyle(
                      fontSize: 11,
                      color: VlColors.hint,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    q.question,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: VlColors.text,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
      ],
    );
  }
}

class _Stat {
  const _Stat({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;
}
