import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/phone.dart';
import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../models/study_models.dart';
import '../../models/user_profile.dart';
import '../../state/app_controller.dart';
import 'privacy_policy_view.dart';

/// Mirrors TMA `AccountSettingsView.jsx`.
class AccountSettingsView extends ConsumerStatefulWidget {
  const AccountSettingsView({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<AccountSettingsView> createState() =>
      _AccountSettingsViewState();
}

class _AccountSettingsViewState extends ConsumerState<AccountSettingsView> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _school;
  String? _gender;
  String? _region;
  String? _phoneError;
  bool _saving = false;
  bool _updatingGrade = false;
  bool _updatingStream = false;
  bool _deleteOpen = false;
  bool _deleting = false;
  String? _deleteReason;
  late final TextEditingController _deleteConfirm;
  late final TextEditingController _deleteNote;

  static const _deleteReasons = <String, String>{
    'taking_break': 'I am taking a break',
    'not_useful': 'The app is not useful for me',
    'credits': 'I ran out of credits',
    'privacy': 'I do not want my data kept',
    'bugs': 'Something is broken or confusing',
    'other': 'Other',
  };

  @override
  void initState() {
    super.initState();
    final p = ref.read(appControllerProvider).userProfile;
    _name = TextEditingController(text: p.name);
    _phone = TextEditingController(text: EthiopianPhone.localPart(p.phoneNumber));
    _school = TextEditingController(text: p.school ?? '');
    _deleteConfirm = TextEditingController();
    _deleteNote = TextEditingController();
    _gender = p.gender;
    _region = p.region;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _school.dispose();
    _deleteConfirm.dispose();
    _deleteNote.dispose();
    super.dispose();
  }

  /// Firebase-style confirm token: Telegram username if set, else display name.
  String _deleteConfirmToken(UserProfile profile) {
    final uname = profile.telegramUsername?.trim();
    if (uname != null && uname.isNotEmpty) return uname;
    final name = profile.name.trim();
    if (name.isNotEmpty) return name;
    if (profile.telegramId != null) return '${profile.telegramId}';
    return 'DELETE';
  }

  void _onPhoneChanged(String raw) {
    final next = EthiopianPhone.digitsOnly(raw);
    final clipped = next.length > EthiopianPhone.localDigits
        ? next.substring(0, EthiopianPhone.localDigits)
        : next;
    if (clipped.isEmpty) {
      setState(() => _phoneError = null);
      return;
    }
    if (clipped.length < EthiopianPhone.localDigits) {
      final left = EthiopianPhone.localDigits - clipped.length;
      setState(() {
        _phoneError =
            'Enter $left more digit${left == 1 ? '' : 's'} after 09.';
      });
      return;
    }
    final check = EthiopianPhone.validate09('${EthiopianPhone.prefix}$clipped');
    setState(() => _phoneError = check.ok ? null : check.error);
  }

  Future<void> _save() async {
    final app = ref.read(appControllerProvider);
    final name = _name.text.trim();
    if (name.length < 2) {
      app.showToast('Enter your name', type: ToastType.error);
      return;
    }
    final phoneCheck =
        EthiopianPhone.validate09('${EthiopianPhone.prefix}${_phone.text}');
    if (!phoneCheck.ok) {
      setState(() => _phoneError = phoneCheck.error);
      app.showToast(phoneCheck.error ?? 'Invalid phone', type: ToastType.error);
      return;
    }
    if (_gender == null) {
      app.showToast('Select your gender', type: ToastType.error);
      return;
    }
    final school = _school.text.trim();
    if (school.isEmpty) {
      app.showToast('Enter your school name', type: ToastType.error);
      return;
    }
    if (_region == null || _region!.isEmpty) {
      app.showToast('Select your region in Ethiopia', type: ToastType.error);
      return;
    }

    setState(() => _saving = true);

    app.setUserProfile(
      (p) => p.copyWith(
        name: name,
        phoneNumber: phoneCheck.phone,
        gender: _gender,
        school: school,
        region: _region,
        profileComplete: true,
      ),
    );
    if (app.isAuthenticated) {
      await app.queueProfileFields({
        'name': name,
        'phoneNumber': phoneCheck.phone,
        'gender': _gender,
        'school': school,
        'region': _region,
      });
      app.showToast('Profile saved');
    } else {
      app.showToast('Profile saved locally (demo)');
    }
    app.setProfileSettingsFocus(false);
    widget.onBack();

    if (mounted) setState(() => _saving = false);
  }

  Future<void> _updateGrade(int grade) async {
    final app = ref.read(appControllerProvider);
    if (_updatingGrade || app.userProfile.grade == grade) return;
    setState(() => _updatingGrade = true);

    app.setAccountGrade(grade);
    if (app.isAuthenticated) {
      await app.queueProfileFields({'grade': grade});
    }
    app.showToast('Grade $grade active');

    if (mounted) setState(() => _updatingGrade = false);
  }

  Future<void> _updateStream(String stream) async {
    final app = ref.read(appControllerProvider);
    if (_updatingStream || app.userProfile.studyStream == stream) return;
    setState(() => _updatingStream = true);
    app.setAccountStream(stream);
    if (app.isAuthenticated) {
      await app.queueProfileFields({'studyStream': stream});
      unawaited(
        app.flushProfileSync(force: true, reason: 'study_stream'),
      );
    }
    app.showToast(stream == 'natural' ? 'Natural science' : 'Social science');
    if (mounted) setState(() => _updatingStream = false);
  }

  Future<void> _deleteAccount() async {
    final app = ref.read(appControllerProvider);
    final token = _deleteConfirmToken(app.userProfile);
    if (_deleteConfirm.text.trim() != token) {
      app.showToast(
        'Type your username exactly to confirm',
        type: ToastType.error,
      );
      return;
    }
    final reason = _deleteReason;
    if (reason == null ||
        (reason == 'other' && _deleteNote.text.trim().length < 2)) {
      app.showToast('Choose a reason to continue', type: ToastType.error);
      return;
    }
    setState(() => _deleting = true);
    if (app.isAuthenticated) {
      try {
        await ref.read(apiClientProvider).delete(
          '/api/user/account',
          body: {
            'reason': reason,
            if (reason == 'other') 'note': _deleteNote.text.trim(),
          },
        );
      } on ApiException catch (e) {
        app.showToast(e.message, type: ToastType.error);
        if (mounted) {
          setState(() {
            _deleting = false;
          });
        }
        return;
      }
    }
    await app.signOut();
    app.showToast('Account deleted');
    if (mounted) {
      setState(() {
        _deleting = false;
        _deleteOpen = false;
        _deleteConfirm.clear();
      });
    }
  }

  InputDecoration _fieldDeco({String? hint}) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: VlColors.hint.withValues(alpha: 0.5)),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: VlColors.accentBlue),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      );

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(appControllerProvider).userProfile;
    final lockedGender = profile.gender;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        GestureDetector(
          onTap: widget.onBack,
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
          'Account Settings & Privacy',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Your name, phone, school, and region help us verify prizes and support your class.',
          style: TextStyle(fontSize: 12, color: VlColors.hint, height: 1.4),
        ),
        const SizedBox(height: 16),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Label(icon: Icons.alternate_email, text: 'Telegram Username'),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        profile.telegramUsername != null &&
                                profile.telegramUsername!.isNotEmpty
                            ? '@${profile.telegramUsername}'
                            : (profile.telegramId != null
                                ? 'TG ${profile.telegramId}'
                                : 'Managed by Telegram'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: VlColors.hint,
                        ),
                      ),
                    ),
                    Icon(Icons.lock_outline, size: 14, color: VlColors.hint),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Not editable in VectorLab.',
                style: TextStyle(fontSize: 10, color: VlColors.hint),
              ),
            ],
          ),
        ),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Label(icon: Icons.person_outline, text: 'Your Name'),
              TextField(
                controller: _name,
                maxLength: 60,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: VlColors.text,
                ),
                decoration: _fieldDeco(hint: 'Your full name').copyWith(
                  counterText: '',
                ),
              ),
            ],
          ),
        ),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Label(icon: Icons.phone_outlined, text: 'Phone Number'),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.15)),
                    ),
                    child: const Text(
                      '09',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: VlColors.text,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _phone,
                      keyboardType: TextInputType.number,
                      maxLength: 8,
                      onChanged: _onPhoneChanged,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 2,
                        color: VlColors.text,
                      ),
                      decoration: _fieldDeco(hint: '12345678').copyWith(
                        counterText: '',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _phoneError ??
                    'Locked to 09 — enter exactly 8 digits. Example: 09 12 34 56 78',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight:
                      _phoneError != null ? FontWeight.w600 : FontWeight.w400,
                  color: _phoneError != null
                      ? VlColors.accentRed
                      : VlColors.hint,
                ),
              ),
            ],
          ),
        ),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Label(text: 'Gender'),
              Row(
                children: [
                  for (final g in ['male', 'female']) ...[
                    Expanded(
                      child: _GenderChip(
                        label: g[0].toUpperCase() + g.substring(1),
                        selected: _gender == g,
                        onTap: () {
                          if (lockedGender != null && lockedGender != g) {
                            ref.read(appControllerProvider).showToast(
                                  'Gender is locked for this account',
                                  type: ToastType.error,
                                );
                            return;
                          }
                          setState(() => _gender = g);
                        },
                      ),
                    ),
                    if (g == 'male') const SizedBox(width: 8),
                  ],
                ],
              ),
              if (lockedGender != null) ...[
                const SizedBox(height: 6),
                const Text(
                  'Gender is locked after it is set once.',
                  style: TextStyle(fontSize: 10, color: VlColors.hint),
                ),
              ],
            ],
          ),
        ),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Label(icon: Icons.school_outlined, text: 'School'),
              TextField(
                controller: _school,
                maxLength: 80,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: VlColors.text,
                ),
                decoration:
                    _fieldDeco(hint: 'Your high school name').copyWith(
                  counterText: '',
                ),
              ),
            ],
          ),
        ),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Label(icon: Icons.place_outlined, text: 'Region in Ethiopia'),
              DropdownButtonFormField<String>(
                value: _region?.isEmpty == true ? null : _region,
                dropdownColor: VlColors.card,
                decoration: _fieldDeco(hint: 'Select region'),
                items: [
                  for (final r in ethiopiaRegions)
                    DropdownMenuItem(
                      value: r,
                      child: Text(r,
                          style: const TextStyle(
                              fontSize: 13, color: VlColors.text)),
                    ),
                ],
                onChanged: (v) => setState(() => _region = v),
              ),
            ],
          ),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: VlColors.accentGreen,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
          ),
          child: Text(_saving ? 'Saving...' : 'Save Profile Details'),
        ),
        const SizedBox(height: 12),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Label(
                  icon: Icons.school, text: 'Academic Grade'),
              Row(
                children: [
                  for (final g in [9, 10, 11, 12])
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: g == 12 ? 0 : 6),
                        child: Material(
                          color: profile.grade == g
                              ? VlColors.accentGreen.withValues(alpha: 0.15)
                              : Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: _updatingGrade
                                ? null
                                : () => _updateGrade(g),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 10),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: profile.grade == g
                                      ? VlColors.accentGreen
                                          .withValues(alpha: 0.3)
                                      : Colors.white.withValues(alpha: 0.1),
                                ),
                              ),
                              child: Text(
                                '$g',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: profile.grade == g
                                      ? VlColors.accentGreen
                                      : VlColors.hint,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (profile.grade == 11 || profile.grade == 12) ...[
          const SizedBox(height: 8),
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Label(
                  icon: Icons.account_tree_outlined,
                  text: 'Stream',
                ),
                const SizedBox(height: 4),
                const Text(
                  'Grade 11 and 12 only show the subjects for this stream.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: VlColors.hint,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final entry in const [
                      ('natural', 'Natural'),
                      ('social', 'Social'),
                    ])
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: entry.$1 == 'natural' ? 6 : 0,
                          ),
                          child: Material(
                            color: profile.studyStream == entry.$1
                                ? VlColors.accentGreen.withValues(alpha: 0.15)
                                : Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              onTap: _updatingStream
                                  ? null
                                  : () => _updateStream(entry.$1),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: profile.studyStream == entry.$1
                                        ? VlColors.accentGreen.withValues(
                                            alpha: 0.3,
                                          )
                                        : Colors.white.withValues(alpha: 0.1),
                                  ),
                                ),
                                child: Text(
                                  entry.$2,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: profile.studyStream == entry.$1
                                        ? VlColors.accentGreen
                                        : VlColors.hint,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        _Card(
          borderColor: VlColors.accentRed.withValues(alpha: 0.35),
          backgroundColor: VlColors.accentRed.withValues(alpha: 0.06),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: VlColors.accentRed.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: VlColors.accentRed.withValues(alpha: 0.30),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        size: 16, color: VlColors.accentRed),
                    SizedBox(width: 8),
                    Text(
                      'Danger zone',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: VlColors.accentRed,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Sign out — neutral session action with clear iconography
              Material(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: () async {
                    final guest = ref.read(appControllerProvider).demoMode;
                    if (guest) {
                      await ref.read(appControllerProvider).requestSignIn();
                      return;
                    }
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: VlColors.card,
                        title: const Text(
                          'Sign out?',
                          style: TextStyle(color: VlColors.text),
                        ),
                        content: const Text(
                          'You will need Telegram again to sign back in.',
                          style: TextStyle(color: VlColors.hint, fontSize: 14),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text(
                              'Sign out',
                              style: TextStyle(color: VlColors.accentRed),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (ok != true || !mounted) return;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      ref.read(appControllerProvider).signOut();
                    });
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: VlColors.accentBlue.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            ref.watch(appControllerProvider).demoMode
                                ? Icons.login_rounded
                                : Icons.logout_rounded,
                            size: 18,
                            color: VlColors.accentBlue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ref.watch(appControllerProvider).demoMode
                                    ? 'Sign in'
                                    : 'Sign out',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: VlColors.text,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                ref.watch(appControllerProvider).demoMode
                                    ? 'Telegram, or a tester code'
                                    : 'End your session on this device',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: VlColors.hint,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: VlColors.hint.withValues(alpha: 0.7),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                height: 1,
                color: VlColors.accentRed.withValues(alpha: 0.18),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PrivacyPolicyView(
                          onBack: () => Navigator.of(context).pop(),
                        ),
                      ),
                    );
                  },
                  child: const Text('Privacy Policy'),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Delete account',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: VlColors.accentRed,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Your VectorLab profile is hidden immediately and this phone is signed out. Quiz history, XP, streaks, and battle records are purged after 30 days. Open the app again in that window to restore the same account. This does not delete your Telegram account.',
                style: TextStyle(
                  fontSize: 12,
                  color: VlColors.hint,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              if (!_deleteOpen)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      _deleteConfirm.clear();
                      setState(() => _deleteOpen = true);
                    },
                    icon: const Icon(Icons.delete_forever_rounded, size: 18),
                    label: const Text('Delete account'),
                    style: FilledButton.styleFrom(
                      backgroundColor: VlColors.accentRed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                )
              else ...[
                DropdownButtonFormField<String>(
                  initialValue: _deleteReason,
                  isExpanded: true,
                  dropdownColor: VlColors.card,
                  decoration: const InputDecoration(
                    labelText: 'Why are you deleting your account?',
                  ),
                  items: [
                    for (final entry in _deleteReasons.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _deleting
                      ? null
                      : (value) => setState(() => _deleteReason = value),
                ),
                if (_deleteReason == 'other') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _deleteNote,
                    maxLength: 200,
                    style: const TextStyle(color: VlColors.text, fontSize: 14),
                    decoration: _fieldDeco(hint: 'Tell us briefly why'),
                  ),
                ],
                const SizedBox(height: 12),
                Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      fontSize: 12,
                      color: VlColors.text,
                      height: 1.45,
                    ),
                    children: [
                      const TextSpan(
                        text: 'To confirm, type ',
                      ),
                      TextSpan(
                        text: _deleteConfirmToken(profile),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: VlColors.accentRed,
                        ),
                      ),
                      const TextSpan(text: ' below.'),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _deleteConfirm,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: VlColors.text,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: _deleteConfirmToken(profile),
                    hintStyle: TextStyle(
                      color: VlColors.accentRed.withValues(alpha: 0.35),
                    ),
                    filled: true,
                    fillColor: VlColors.accentRed.withValues(alpha: 0.08),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: VlColors.accentRed.withValues(alpha: 0.40),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: VlColors.accentRed.withValues(alpha: 0.40),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: VlColors.accentRed,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _deleting
                            ? null
                            : () => setState(() {
                                  _deleteOpen = false;
                                  _deleteConfirm.clear();
                                }),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: VlColors.text,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.15),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: _deleting ||
                                _deleteConfirm.text.trim() !=
                                    _deleteConfirmToken(profile)
                            ? null
                            : _deleteAccount,
                        style: FilledButton.styleFrom(
                          backgroundColor: VlColors.accentRed,
                          disabledBackgroundColor:
                              VlColors.accentRed.withValues(alpha: 0.35),
                          foregroundColor: Colors.white,
                          disabledForegroundColor:
                              Colors.white.withValues(alpha: 0.55),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        child: Text(
                          _deleting ? 'Deleting…' : 'Delete forever',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.child,
    this.borderColor,
    this.backgroundColor,
  });

  final Widget child;
  final Color? borderColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: backgroundColor ?? VlColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: borderColor ?? Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: child,
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({this.icon, required this.text});

  final IconData? icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: VlColors.hint),
            const SizedBox(width: 6),
          ],
          Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: VlColors.hint,
            ),
          ),
        ],
      ),
    );
  }
}

class _GenderChip extends StatelessWidget {
  const _GenderChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? VlColors.accentPurple.withValues(alpha: 0.15)
          : Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? VlColors.accentPurple.withValues(alpha: 0.3)
                  : Colors.white.withValues(alpha: 0.1),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? VlColors.accentPurple : VlColors.hint,
            ),
          ),
        ),
      ),
    );
  }
}
