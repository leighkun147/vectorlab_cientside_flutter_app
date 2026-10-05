import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../state/app_controller.dart';

/// Small card over the screen the guest is already on.
class SignInPromptCard extends ConsumerStatefulWidget {
  const SignInPromptCard({super.key});

  @override
  ConsumerState<SignInPromptCard> createState() => _SignInPromptCardState();
}

class _SignInPromptCardState extends ConsumerState<SignInPromptCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  Future<void> _close(Future<void> Function() then) async {
    if (_closing) return;
    _closing = true;
    await _anim.reverse();
    if (!mounted) return;
    await then();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _anim, curve: Curves.easeOut);
    final scale = Tween<double>(begin: 0.96, end: 1).animate(fade);

    return FadeTransition(
      opacity: fade,
      child: Stack(
        children: [
          GestureDetector(
            onTap: () => _close(
              () async => ref.read(appControllerProvider).dismissSignInPrompt(),
            ),
            child: const ColoredBox(color: Color(0x99000000)),
          ),
          Center(
            child: ScaleTransition(
              scale: scale,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Material(
                  color: VlColors.card,
                  elevation: 12,
                  shadowColor: Colors.black,
                  borderRadius: BorderRadius.circular(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: VlColors.accentBlue.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.login_rounded,
                              color: VlColors.accentBlue,
                              size: 22,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Please sign in',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: VlColors.text,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Sign in to continue. You can keep looking around until you do.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: VlColors.hint,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: TextButton(
                                  onPressed: () => _close(
                                    () async => ref
                                        .read(appControllerProvider)
                                        .dismissSignInPrompt(),
                                  ),
                                  child: const Text(
                                    'Not now',
                                    style: TextStyle(color: VlColors.hint),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton(
                                  onPressed: () => _close(
                                    () => ref
                                        .read(appControllerProvider)
                                        .confirmSignInPrompt(),
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: VlColors.accentBlue,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: const Text('Sign in'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
