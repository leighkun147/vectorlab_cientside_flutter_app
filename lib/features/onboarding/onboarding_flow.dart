import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/phone.dart';
import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../models/app_tab.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';

/// Mirrors TMA `OnboardingFlow.jsx` — grade → gender → phone.
class OnboardingFlow extends ConsumerStatefulWidget {
  const OnboardingFlow({super.key});

  @override
  ConsumerState<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends ConsumerState<OnboardingFlow> {
  int _step = 0;
  int _grade = 12;
  String? _gender;
  final _phone = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final check = EthiopianPhone.validate09(
      '${EthiopianPhone.prefix}${_phone.text.trim()}',
    );
    if (!check.ok || check.phone == null) {
      ref.read(appControllerProvider).showToast(
            check.error ?? 'Enter exactly 8 digits after 09.',
            type: ToastType.error,
          );
      return;
    }
    setState(() => _submitting = true);
    final app = ref.read(appControllerProvider);
    final phone = check.phone!;
    app.selectedGrade = _grade;

    try {
      if (app.isAuthenticated) {
        // Mirror TMA OnboardingFlow: only dismiss after server onboard succeeds.
        // Finishing locally on failure left is_first_time=1 → overlay every launch.
        final data = await ref.read(apiClientProvider).post(
          '/api/user/onboard',
          body: {
            // Prefer real display name — never ship placeholder "Student".
            'name': app.userProfile.name.trim().isEmpty ||
                    app.userProfile.name.trim().toLowerCase() == 'student'
                ? (app.userProfile.telegramUsername ?? 'Student')
                : app.userProfile.name.trim(),
            'username': app.userProfile.name.trim().isEmpty ||
                    app.userProfile.name.trim().toLowerCase() == 'student'
                ? (app.userProfile.telegramUsername ?? 'Student')
                : app.userProfile.name.trim(),
            'grade': _grade,
            'gender': _gender,
            'phoneNumber': phone,
            'notificationsEnabled': false,
          },
        );
        final profile = data['profile'];
        if (profile is Map) {
          app.applyProfileFromApi(Map<String, dynamic>.from(profile));
        }
        app.setUserProfile(
          (p) => p.copyWith(
            grade: _grade,
            gender: _gender,
            phoneNumber: phone,
            profileComplete: true,
            isFirstTime: false,
          ),
        );
      } else {
        app.setUserProfile(
          (p) => p.copyWith(
            grade: _grade,
            gender: _gender,
            phoneNumber: phone,
            profileComplete: true,
            isFirstTime: false,
          ),
        );
      }

      app.setActiveTab(AppTab.study);
      await app.finishOnboarding();
      app.showToast(
        app.isAuthenticated ? 'You’re in — time to study' : 'Welcome to VectorLab',
      );
    } on ApiException catch (e) {
      app.showToast(
        e.message.isNotEmpty ? e.message : 'Could not finish setup',
        type: ToastType.error,
      );
    } catch (_) {
      app.showToast('Could not finish setup', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    if (!app.onboardingVisible) return const SizedBox.shrink();

    final titles = ['Your year?', 'How to call you?', 'For prizes'];
    final eyebrows = ['Grade', 'You', 'Phone'];

    return Material(
      color: Colors.black.withValues(alpha: 0.86),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // No Skip — TMA requires onboard write so is_first_time clears.
              const Spacer(),
              Text(
                eyebrows[_step],
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: VlColors.accentGreen,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                titles[_step],
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: VlColors.text,
                ),
              ),
              const SizedBox(height: 28),
              if (_step == 0)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in [9, 10, 11, 12])
                      _Pill(
                        label: 'Grade $g',
                        selected: _grade == g,
                        onTap: () => setState(() => _grade = g),
                      ),
                  ],
                )
              else if (_step == 1)
                Row(
                  children: [
                    Expanded(
                      child: _Pill(
                        label: 'Male',
                        selected: _gender == 'male',
                        onTap: () => setState(() => _gender = 'male'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _Pill(
                        label: 'Female',
                        selected: _gender == 'female',
                        onTap: () => setState(() => _gender = 'female'),
                      ),
                    ),
                  ],
                )
              else
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  maxLength: EthiopianPhone.localDigits,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  style: const TextStyle(color: VlColors.text, fontSize: 18),
                  decoration: InputDecoration(
                    prefixText: '${EthiopianPhone.prefix} ',
                    prefixStyle: const TextStyle(
                      color: VlColors.hint,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                    counterText: '',
                    hintText: '12345678',
                    hintStyle: TextStyle(
                        color: VlColors.hint.withValues(alpha: 0.4)),
                    helperText: '8 digits after 09',
                    helperStyle: const TextStyle(
                      color: VlColors.hint,
                      fontSize: 11,
                    ),
                    filled: true,
                    fillColor: VlColors.card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              const Spacer(),
              FilledButton(
                onPressed: _submitting
                    ? null
                    : () {
                        if (_step == 0) {
                          setState(() => _step = 1);
                        } else if (_step == 1) {
                          if (_gender == null) {
                            ref.read(appControllerProvider).showToast(
                                  'Pick an option',
                                  type: ToastType.error,
                                );
                            return;
                          }
                          setState(() => _step = 2);
                        } else {
                          _finish();
                        }
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: VlColors.accentGreen,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(_step == 2 ? 'Finish' : 'Continue'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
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
          ? VlColors.accentGreen.withValues(alpha: 0.15)
          : VlColors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? VlColors.accentGreen
                  : Colors.white.withValues(alpha: 0.1),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: selected ? VlColors.accentGreen : VlColors.text,
            ),
          ),
        ),
      ),
    );
  }
}
