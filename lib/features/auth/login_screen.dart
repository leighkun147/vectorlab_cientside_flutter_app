import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/api_config.dart';
import '../../core/theme/vl_colors.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';

/// Login gate — same CF API as TMA once a JWT exists.
/// Native Telegram Login Widget needs Worker changes; those are out of scope.
class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              FilledButton(
                onPressed: () {
                  ref.read(appControllerProvider).showToast(
                        'Sign in via the VectorLab Mini App in Telegram. This client uses that same API — native Login Widget is not on the live Worker. Use demo packs to explore.',
                        type: ToastType.info,
                      );
                },
                style: FilledButton.styleFrom(
                  backgroundColor: VlColors.accentBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Login with Telegram'),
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
                'One account with the Mini App.\nWe call the same Cloudflare API — we do not fork the backend.',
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
