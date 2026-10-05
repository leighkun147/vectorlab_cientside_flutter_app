import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../data/telegram_share.dart';
import '../../models/study_models.dart';
import '../../models/user_profile.dart';
import '../../state/app_controller.dart';
import '../../widgets/credit_usage_bar.dart';
import 'account_settings_view.dart';
import 'saved_mistakes_library.dart';
import 'study_plan_view.dart';

const _supportBotUrl = 'https://t.me/Vectorlabs_admin_bot';

/// Pixel-close port of TMA `ProfileTab.jsx`.
class ProfileTab extends ConsumerStatefulWidget {
  const ProfileTab({super.key});

  @override
  ConsumerState<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends ConsumerState<ProfileTab> {
  bool _editingName = false;
  bool _savingName = false;
  bool _sharingProfile = false;
  AchievementBadge? _expandedBadge;
  late final TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    final app = ref.read(appControllerProvider);
    final name = app.userProfile.name;
    _nameCtrl = TextEditingController(text: name);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _shareProfile() async {
    if (_sharingProfile) return;
    final app = ref.read(appControllerProvider);
    final uid = app.userUid;
    if (!app.isAuthenticated || uid == null || uid.isEmpty) {
      app.showToast('Sign in to share your profile', type: ToastType.error);
      return;
    }
    setState(() => _sharingProfile = true);
    try {
      final card = await ref.read(apiClientProvider).createProfileShareCard(uid);
      await openWorkerTelegramShare(
        card,
        fallbackText: 'Check out my VectorLab profile and achievements',
      );
      app.showToast('Link share opened');
    } catch (e) {
      try {
        await openTelegramUrl(
          telegramShareSheetUrl(
            miniAppStartLink('profile_$uid'),
            'Check out my VectorLab profile and achievements',
          ),
        );
        app.showToast('Link share opened');
      } catch (_) {
        app.showToast(
          e is ApiException ? e.message : 'Could not open Telegram share',
          type: ToastType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _sharingProfile = false);
    }
  }

  Future<void> _saveName() async {
    final next = _nameCtrl.text.trim();
    if (next.isEmpty) return;
    final app = ref.read(appControllerProvider);
    if (!app.isAuthenticated) {
      app.setUserProfile((p) => p.copyWith(name: next));
      setState(() => _editingName = false);
      return;
    }
    setState(() => _savingName = true);
    try {
      app.setUserProfile((p) => p.copyWith(name: next));
      await app.queueProfileFields({'name': next});
      if (mounted) setState(() => _editingName = false);
      app.showToast('Name updated');
    } catch (_) {
      app.showToast('Could not update your name right now', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _openSupport() async {
    final app = ref.read(appControllerProvider);
    final uri = Uri.parse(_supportBotUrl);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) {
        app.showToast('Could not open Support bot', type: ToastType.error);
      }
    } catch (_) {
      app.showToast('Could not open Support bot', type: ToastType.error);
    }
  }

  String _avatarGlyph(String name) {
    final cleaned = name.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (cleaned.isEmpty) return 'VL';
    return cleaned.substring(0, cleaned.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    final profile = app.userProfile;
    final displayName =
        profile.name.isEmpty ? 'VectorLab Student' : profile.name;

    if (app.profileLibraryFocus) {
      return SavedMistakesLibrary(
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

    if (app.profileStudyPlanFocus) {
      return const StudyPlanScreen();
    }

    final libraryCount = app.vault.length + app.savedQuestions.length;
    final sprintsValue = profile.sprints;
    final tgId = profile.telegramId ??
        (app.userUid != null && app.userUid!.startsWith('telegram_')
            ? int.tryParse(app.userUid!.substring('telegram_'.length))
            : null);
    final uname = profile.telegramUsername;
    final gender = profile.gender;

    final badges = profile.achievements;

    return Stack(
      children: [
        ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        // ── Hero (TMA) ──────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                VlColors.accentBlue.withValues(alpha: 0.15),
                VlColors.accentGreen.withValues(alpha: 0.10),
              ],
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [VlColors.accentBlue, VlColors.accentGreen],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: VlColors.accentBlue.withValues(alpha: 0.20),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  _avatarGlyph(displayName),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_editingName)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _nameCtrl,
                        maxLength: 60,
                        style: const TextStyle(
                          color: VlColors.text,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: 'Your name',
                          hintStyle: TextStyle(
                            color: VlColors.hint.withValues(alpha: 0.5),
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.10),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.20),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.20),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _savingName ? null : _saveName,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: VlColors.accentGreen.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _savingName ? '...' : 'Save',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: VlColors.accentGreen,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        displayName,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: VlColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        _nameCtrl.text = profile.name;
                        setState(() => _editingName = true);
                      },
                      child: const Text(
                        '✏️',
                        style: TextStyle(fontSize: 10),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _sharingProfile ? null : _shareProfile,
                      child: Icon(
                        Icons.ios_share,
                        size: 16,
                        color: _sharingProfile
                            ? VlColors.hint
                            : VlColors.accentGreen,
                      ),
                    ),
                  ],
                ),
              if (uname != null && uname.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '@$uname',
                  style: const TextStyle(fontSize: 10, color: VlColors.hint),
                ),
              ],
              if (tgId != null) ...[
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 10, color: VlColors.hint),
                    children: [
                      const TextSpan(text: 'ID: '),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.20),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$tgId',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: VlColors.accentGreen,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (badges.isEmpty)
                const Text(
                  'No achievements yet — keep practicing',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, color: VlColors.hint),
                )
              else
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final badge in badges)
                      _AchievementChip(
                        badge: badge,
                        onTap: () => setState(() => _expandedBadge = badge),
                      ),
                  ],
                ),
              if (app.displayCredits != null) ...[
                const SizedBox(height: 12),
                CreditUsageBar(credits: app.displayCredits!),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  _Chip(label: 'Grade ${profile.grade}'),
                  if (gender != null && gender.isNotEmpty)
                    _Chip(
                      label: gender[0].toUpperCase() + gender.substring(1),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ── Scholar Statistics ──────────────────────────────────
        const Text(
          '📊 Scholar Statistics',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.35,
          children: [
            _StatCell(
              icon: Icons.bolt,
              value: _formatXp(profile.xp),
              label: 'Total XP',
              color: VlColors.accentGreen,
            ),
            _StatCell(
              icon: Icons.local_fire_department,
              value: '${profile.streak} Days',
              label: 'Current Streak',
              color: VlColors.accentOrange,
            ),
            _StatCell(
              icon: Icons.menu_book_outlined,
              value: '$sprintsValue',
              label: 'Sprints',
              color: VlColors.accentPurple,
            ),
          ],
        ),
        const SizedBox(height: 20),
        const StudyPlanEntryCard(),

        // ── Action rows (TMA order — no Sync card, no chevron, no Sign out) ───
        _ActionRow(
          icon: Icons.bookmark,
          iconColor: VlColors.accentBlue,
          title: 'Saved & Mistakes',
          subtitle: libraryCount > 0
              ? '${app.savedQuestions.length} saved · ${app.vault.length} mistakes'
              : 'Review local saved and mistaken questions',
          badge: libraryCount > 0 ? '$libraryCount' : null,
          onTap: () =>
              ref.read(appControllerProvider).setProfileLibraryFocus(true),
        ),
        _ActionRow(
          icon: Icons.help_outline,
          iconColor: VlColors.accentOrange,
          title: 'Help & Support',
          onTap: _openSupport,
        ),
        _ActionRow(
          icon: Icons.flag_outlined,
          iconColor: VlColors.accentRed,
          title: 'Report a player',
          subtitle: 'Opens the support bot so we can review abuse',
          onTap: _openSupport,
        ),
        const _ActionRow(
          icon: Icons.description_outlined,
          iconColor: VlColors.hint,
          title: 'App Documentation',
          // Dead row — parity with TMA (no handler).
        ),
        _ActionRow(
          icon: Icons.shield_outlined,
          iconColor: VlColors.accentPurple,
          title: 'Account Settings & Privacy',
          subtitle: 'Name, grade, phone · Telegram username is locked',
          onTap: () =>
              ref.read(appControllerProvider).setProfileSettingsFocus(true),
        ),
      ],
        ),
        if (_expandedBadge != null)
          _AchievementLightbox(
            badge: _expandedBadge!,
            onClose: () => setState(() => _expandedBadge = null),
          ),
      ],
    );
  }

  String _formatXp(int xp) {
    final s = xp.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final fromEnd = s.length - i;
      buf.write(s[i]);
      if (fromEnd > 1 && fromEnd % 3 == 1) buf.write(',');
    }
    return buf.toString();
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: VlColors.text,
        ),
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: VlColors.text,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: VlColors.hint,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.badge,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final String? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Row(
              children: [
                Icon(icon, color: iconColor, size: 16),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: VlColors.text,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: const TextStyle(
                            fontSize: 10,
                            color: VlColors.hint,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (badge != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: VlColors.accentBlue.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badge!,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: VlColors.accentBlue,
                      ),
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

class _AchievementChip extends StatelessWidget {
  const _AchievementChip({required this.badge, required this.onTap});

  final AchievementBadge badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final repeat = badge.timesUnlocked > 1 ? 'x${badge.timesUnlocked}' : '';
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withValues(alpha: 0.2),
          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              badge.assetPath,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.emoji_events,
                size: 14,
                color: VlColors.accentGreen,
              ),
            ),
            if (repeat.isNotEmpty)
              Align(
                alignment: Alignment.bottomLeft,
                child: Container(
                  margin: const EdgeInsets.all(1),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    repeat,
                    style: const TextStyle(
                      fontSize: 8,
                      height: 1.2,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AchievementLightbox extends StatelessWidget {
  const _AchievementLightbox({required this.badge, required this.onClose});

  final AchievementBadge badge;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final repeat = badge.timesUnlocked > 1 ? 'x${badge.timesUnlocked}' : '';
    return Positioned.fill(
      child: GestureDetector(
        onTap: onClose,
        child: ColoredBox(
          color: Colors.black.withValues(alpha: 0.7),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () {},
                  child: Container(
                    width: 220,
                    height: 220,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black.withValues(alpha: 0.3),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                        width: 2,
                      ),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          badge.assetPath,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.emoji_events,
                            size: 72,
                            color: VlColors.accentGreen,
                          ),
                        ),
                        if (repeat.isNotEmpty)
                          Align(
                            alignment: Alignment.bottomLeft,
                            child: Container(
                              margin: const EdgeInsets.all(12),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.75),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                repeat,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  badge.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                if (badge.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      badge.description,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Tap outside the badge to close',
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.white.withValues(alpha: 0.45),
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
