import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/api_config.dart';
import '../../core/theme/vl_colors.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';

/// Login gate — Telegram Login Widget (Custom Tab) or local demo packs.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _demoOpening = false;
  bool _telegramLaunching = false;
  // ChangeNotifierProvider reuses the same instance — track gate locally.
  bool _wasInApp = false;

  Future<void> _openTelegramLogin() async {
    final app = ref.read(appControllerProvider);
    if (_telegramLaunching || app.telegramLoginPending) return;

    setState(() => _telegramLaunching = true);
    app.beginTelegramLogin();

    final uri = Uri.parse(ApiConfig.telegramLoginUrl());
    try {
      final ok = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!ok) {
        throw Exception('Could not open Telegram login');
      }
    } catch (e) {
      app.cancelTelegramLogin();
      app.showToast(
        'Could not open login: $e',
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _telegramLaunching = false);
    }
  }

  Future<void> _enterDemo() async {
    final app = ref.read(appControllerProvider);
    if (app.canEnterApp || _demoOpening) return;
    setState(() => _demoOpening = true);
    try {
      // Paint “Opening…” past the gesture frame before inserting AppShell.
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!mounted) return;
      ref.read(appControllerProvider).enterDemoMode();
    } finally {
      if (mounted) setState(() => _demoOpening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    ref.listen<AppController>(appControllerProvider, (prev, next) {
      final nowIn = next.canEnterApp;
      if (_wasInApp && !nowIn && (_demoOpening || _telegramLaunching)) {
        setState(() {
          _demoOpening = false;
          _telegramLaunching = false;
        });
      }
      _wasInApp = nowIn;
    });
    final waitingTelegram = app.telegramLoginPending;
    final busy = _demoOpening || _telegramLaunching || waitingTelegram;

    return Scaffold(
      backgroundColor: VlColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(flex: 2),
              const Text(
                'VectorLab',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  color: VlColors.accentGreen,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Gamified exam prep for Ethiopian students.\nSame backend as the Telegram Mini App.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: VlColors.hint,
                ),
              ),
              const Spacer(flex: 2),
              if (app.sessionKickMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: VlColors.accentRed.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: VlColors.accentRed.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    app.sessionKickMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: VlColors.accentRed,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (waitingTelegram) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: VlColors.secondaryBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: VlColors.border),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: VlColors.accentGreen,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Complete sign-in in Telegram…',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: VlColors.text,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Authorize in the browser, then you will return here automatically.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: VlColors.hint,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextButton(
                        onPressed: () =>
                            ref.read(appControllerProvider).cancelTelegramLogin(),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(color: VlColors.hint),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              FilledButton(
                onPressed: busy ? null : _openTelegramLogin,
                style: FilledButton.styleFrom(
                  backgroundColor: VlColors.accentBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      VlColors.accentBlue.withValues(alpha: 0.4),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(
                  _telegramLaunching
                      ? 'Opening Telegram…'
                      : 'Login with Telegram',
                ),
              ),
              if (ApiConfig.allowDemoPacks) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: busy ? null : _enterDemo,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: VlColors.text,
                    side: const BorderSide(color: VlColors.borderStrong),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(
                    _demoOpening ? 'Opening…' : 'Continue with demo packs',
                  ),
                ),
              ],
              const SizedBox(height: 24),
              const Text(
                'One account with the Mini App.\nTelegram login uses the same Cloudflare API.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: VlColors.hint, height: 1.4),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
