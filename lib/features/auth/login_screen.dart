import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/api_config.dart';
import '../../core/theme/vl_colors.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';

/// Telegram Login entry — Custom Tab / Login Widget host on CF.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _launching = false;
  String? _error;

  Future<void> _loginWithTelegram() async {
    setState(() {
      _launching = true;
      _error = null;
    });

    // Hosted Login Widget / OAuth page on the Worker (to be deployed).
    // Falls back to documenting the deep-link path if the page 404s.
    final loginUri = Uri.parse(
      '${ApiConfig.apiBaseUrl.replaceAll(RegExp(r'/$'), '')}/auth/telegram-login'
      '?redirect=${Uri.encodeComponent('vectorlab://auth-callback')}',
    );

    try {
      final ok = await launchUrl(
        loginUri,
        mode: LaunchMode.externalApplication,
      );
      if (!ok) {
        setState(() {
          _error =
              'Could not open Telegram login. Install Telegram or try again.';
        });
      } else {
        ref.read(appControllerProvider).showToast(
              'Complete login in Telegram, then return here',
              type: ToastType.info,
            );
      }
    } catch (_) {
      setState(() {
        _error =
            'Telegram login failed to launch. Install Telegram or use the web fallback.';
      });
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);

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
                'Gamified exam prep for Ethiopian students.\nSign in with Telegram to sync XP, credits, and battles.',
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
              if (_error != null) ...[
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: VlColors.accentOrange,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton(
                onPressed: _launching ? null : _loginWithTelegram,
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
                child: _launching
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Login with Telegram'),
              ),
              if (ApiConfig.allowDemoPacks) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () =>
                      ref.read(appControllerProvider).enterDemoMode(),
                  child: const Text(
                    'Continue with demo packs',
                    style: TextStyle(
                      color: VlColors.hint,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              const Text(
                'One account across Mini App + Android.\nLogging in here signs out other devices.',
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
