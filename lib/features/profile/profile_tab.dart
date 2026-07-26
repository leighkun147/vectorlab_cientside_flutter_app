import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../../widgets/credit_usage_bar.dart';
import 'account_settings_view.dart';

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
  bool _syncing = false;
  Map<String, dynamic>? _credits;
  late final TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    final name = ref.read(appControllerProvider).userProfile.name;
    _nameCtrl = TextEditingController(text: name);
    Future.microtask(_refreshCredits);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshCredits() async {
    final app = ref.read(appControllerProvider);
    if (!app.isAuthenticated) return;
    try {
      final data = await ref.read(apiClientProvider).fetchCredits();
      if (!mounted) return;
      setState(() => _credits = data);
      app.setUserProfile(
        (p) => p.copyWith(
          creditsBalance:
              int.tryParse('${data['credits_balance'] ?? p.creditsBalance}') ??
                  p.creditsBalance,
          tierLevel: (data['tier_level'] ?? p.tierLevel).toString(),
        ),
      );
    } catch (_) {}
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
      final data =
          await ref.read(apiClientProvider).updateProfile({'name': next});
      final profile = data['profile'];
      if (profile is Map) {
        app.applyProfileFromApi(Map<String, dynamic>.from(profile));
      } else {
        app.setUserProfile((p) => p.copyWith(name: next));
      }
      if (mounted) setState(() => _editingName = false);
      app.showToast('Name updated');
    } on ApiException catch (e) {
      app.showToast(e.message, type: ToastType.error);
    } catch (_) {
      app.showToast('Could not update your name right now', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _syncWithServer() async {
    final app = ref.read(appControllerProvider);
    if (!app.isAuthenticated) {
      app.showToast('Sign in to sync with the server', type: ToastType.error);
      return;
    }
    setState(() => _syncing = true);
    try {
      final flushed = await app.flushPendingSessionsPublic(silent: true);
      if (!flushed) {
        app.showToast('Still offline — sessions saved locally',
            type: ToastType.error);
        return;
      }
      final profileData = await ref.read(apiClientProvider).fetchProfile();
      final profile = profileData['profile'];
      if (profile is Map) {
        app.applyProfileFromApi(Map<String, dynamic>.from(profile));
      }
      await _refreshCredits();
      app.showToast('Profile synced · nothing pending');
    } on ApiException catch (e) {
      app.showToast(e.message, type: ToastType.error);
    } catch (_) {
      app.showToast('Could not reach server', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _syncing = false);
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

    final libraryCount = app.vault.length + app.savedQuestions.length;
    final sprintsValue = profile.sprints;
    final tgId = profile.telegramId ??
        (app.userUid != null && app.userUid!.startsWith('telegram_')
            ? int.tryParse(app.userUid!.substring('telegram_'.length))
            : null);
    final uname = profile.telegramUsername;
    final gender = profile.gender;

    return ListView(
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
              if (_credits != null) ...[
                const SizedBox(height: 12),
                CreditUsageBar(credits: _credits!),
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
              icon: Icons.track_changes,
              value: '${profile.accuracy}%',
              label: 'Accuracy',
              color: VlColors.accentBlue,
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

        // ── Action rows (TMA order — no chevron, no Sign out) ───
        _ActionRow(
          icon: Icons.sync,
          iconColor: VlColors.accentGreen,
          title: 'Sync with Server',
          subtitle: _syncing
              ? 'Syncing…'
              : 'Flush offline sessions · refresh profile & credits',
          onTap: _syncing ? null : _syncWithServer,
        ),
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

class _MistakesLibrary extends ConsumerWidget {
  const _MistakesLibrary({required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final vault = app.vault;
    final saved = app.savedQuestions;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        GestureDetector(
          onTap: onBack,
          child: const Row(
            children: [
              Icon(Icons.arrow_back, size: 16, color: VlColors.accentGreen),
              SizedBox(width: 8),
              Text(
                'Back to Profile',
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
          'Saved & Mistakes',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${saved.length} saved · ${vault.length} mistakes',
          style: const TextStyle(fontSize: 12, color: VlColors.hint),
        ),
        const SizedBox(height: 16),
        if (vault.isEmpty && saved.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Text(
              'Nothing saved yet. Wrong Study answers land in Mistakes.',
              textAlign: TextAlign.center,
              style: TextStyle(color: VlColors.hint, fontSize: 13),
            ),
          )
        else ...[
          if (vault.isNotEmpty) ...[
            const Text(
              'Mistakes',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: VlColors.text,
              ),
            ),
            const SizedBox(height: 8),
            for (final q in vault.reversed)
              _QuestionTile(topic: q.topic, text: q.question),
          ],
          if (saved.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Saved',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: VlColors.text,
              ),
            ),
            const SizedBox(height: 8),
            for (final q in saved.reversed)
              _QuestionTile(topic: q.topic, text: q.question),
          ],
        ],
      ],
    );
  }
}

class _QuestionTile extends StatelessWidget {
  const _QuestionTile({required this.topic, required this.text});
  final String topic;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (topic.isNotEmpty)
            Text(
              topic,
              style: const TextStyle(
                fontSize: 11,
                color: VlColors.hint,
                fontWeight: FontWeight.w500,
              ),
            ),
          if (topic.isNotEmpty) const SizedBox(height: 6),
          Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: VlColors.text,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}
