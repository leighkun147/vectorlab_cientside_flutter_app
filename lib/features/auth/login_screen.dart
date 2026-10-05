import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/api_config.dart';
import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../../widgets/vl_press_scale.dart';
import 'telegram_login_launch.dart';

/// Login gate. Telegram is the path everyone sees. Testers use the small
/// corner control, which only submits 8 digits to the Worker.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _demoOpening = false;
  bool _testerOpening = false;
  bool _telegramLaunching = false;
  bool _testerPage = false;
  bool _wasInApp = false;

  @override
  void initState() {
    super.initState();
    telegramLoginLauncher.prepare();
  }

  Future<void> _openTelegramLogin() async {
    final app = ref.read(appControllerProvider);
    if (_telegramLaunching || app.telegramLoginPending) return;

    setState(() => _telegramLaunching = true);
    app.beginTelegramLogin();

    try {
      await telegramLoginLauncher.open();
    } catch (e) {
      app.cancelTelegramLogin();
      app.showToast('Could not open login: $e', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _telegramLaunching = false);
    }
  }

  Future<void> _enterDemo() async {
    final app = ref.read(appControllerProvider);
    if (app.canEnterApp || _demoOpening || _testerOpening) return;
    setState(() => _demoOpening = true);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      if (!mounted) return;
      ref.read(appControllerProvider).enterDemoMode();
    } finally {
      if (mounted) setState(() => _demoOpening = false);
    }
  }

  void _openTesterPage() {
    final app = ref.read(appControllerProvider);
    if (app.canEnterApp ||
        _demoOpening ||
        _testerOpening ||
        _telegramLaunching ||
        app.telegramLoginPending) {
      return;
    }
    setState(() => _testerPage = true);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    ref.listen<AppController>(appControllerProvider, (prev, next) {
      final nowIn = next.canEnterApp;
      if (_wasInApp &&
          !nowIn &&
          (_demoOpening || _testerOpening || _telegramLaunching)) {
        setState(() {
          _demoOpening = false;
          _testerOpening = false;
          _telegramLaunching = false;
        });
      }
      if (nowIn && _testerPage) {
        setState(() => _testerPage = false);
      }
      _wasInApp = nowIn;
    });
    final waitingTelegram = app.telegramLoginPending || app.authHydrating;
    final busy =
        _demoOpening || _testerOpening || _telegramLaunching || waitingTelegram;

    return Scaffold(
      backgroundColor: VlColors.background,
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeIn,
          child: _testerPage
            ? _TesterLoginPage(
                key: const ValueKey('tester'),
                busy: _testerOpening || app.authHydrating,
                onBack: _testerOpening || app.authHydrating
                    ? null
                    : () => setState(() => _testerPage = false),
                onSubmit: (password) async {
                  if (_testerOpening) return;
                  setState(() => _testerOpening = true);
                  try {
                    await ref
                        .read(appControllerProvider)
                        .loginWithPlayTester(password);
                  } finally {
                    if (mounted) setState(() => _testerOpening = false);
                  }
                },
              )
            : Stack(
                key: const ValueKey('telegram'),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Spacer(flex: 3),
                        const _LoginMark(),
                        const SizedBox(height: 18),
                        const Text(
                          'VectorLab',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: VlColors.text,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Same account as the Telegram Mini App.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.4,
                            color: VlColors.hint,
                          ),
                        ),
                        const SizedBox(height: 28),
                        VlPressScale(
                          enabled: !busy,
                          child: FilledButton(
                            onPressed: busy ? null : _openTelegramLogin,
                            style: FilledButton.styleFrom(
                              backgroundColor: VlColors.accentBlue,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: VlColors.accentBlue,
                              disabledForegroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 180),
                              switchInCurve: Curves.easeOut,
                              switchOutCurve: Curves.easeIn,
                              child: waitingTelegram
                                  ? const _LoginBusyLabel(
                                      key: ValueKey('finish'),
                                      label: 'Finishing sign-in…',
                                    )
                                  : _telegramLaunching
                                  ? const _LoginBusyLabel(
                                      key: ValueKey('open'),
                                      label: 'Opening Telegram…',
                                    )
                                  : const Text(
                                      'Login with Telegram',
                                      key: ValueKey('idle'),
                                    ),
                            ),
                          ),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOut,
                          child: waitingTelegram && !app.authHydrating
                              ? TextButton(
                                  onPressed: () {
                                    ref
                                        .read(appControllerProvider)
                                        .cancelTelegramLogin();
                                    telegramLoginLauncher.close();
                                  },
                                  child: const Text(
                                    'Cancel',
                                    style: TextStyle(color: VlColors.hint),
                                  ),
                                )
                              : const SizedBox(width: double.infinity),
                        ),
                        if (ApiConfig.allowDemoPacks) ...[
                          const SizedBox(height: 4),
                          VlPressScale(
                            enabled: !busy,
                            child: OutlinedButton(
                              onPressed: busy ? null : _enterDemo,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: VlColors.text,
                                side: const BorderSide(
                                  color: VlColors.borderStrong,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              child: Text(
                                _demoOpening
                                    ? 'Opening…'
                                    : 'Continue with demo packs',
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        const Text(
                          'Approve in Telegram and you are back on your account.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: VlColors.hint,
                            height: 1.4,
                          ),
                        ),
                        const Spacer(flex: 4),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: IconButton(
                      tooltip: 'Tester',
                      visualDensity: VisualDensity.compact,
                      onPressed: busy ? null : _openTesterPage,
                      icon: Icon(
                        Icons.vpn_key_outlined,
                        size: 16,
                        color: VlColors.hint.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                ],
              ),
        ),
      ),
    );
  }
}

class _TesterLoginPage extends StatefulWidget {
  const _TesterLoginPage({
    super.key,
    required this.busy,
    required this.onBack,
    required this.onSubmit,
  });

  final bool busy;
  final VoidCallback? onBack;
  final Future<void> Function(String password) onSubmit;

  @override
  State<_TesterLoginPage> createState() => _TesterLoginPageState();
}

class _TesterLoginPageState extends State<_TesterLoginPage> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final digits = _controller.text.trim();
    if (!RegExp(r'^\d{8}$').hasMatch(digits)) {
      setState(() => _error = 'Tester password must be 8 digits.');
      return;
    }
    setState(() => _error = null);
    try {
      await widget.onSubmit(digits);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not sign in as tester.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Back',
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back, color: VlColors.text),
            ),
          ),
          const Spacer(),
          const Text(
            'Log in as a tester',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: VlColors.text,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Enter the 8-digit tester password.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.4, color: VlColors.hint),
          ),
          const SizedBox(height: 22),
          TextField(
            controller: _controller,
            autofocus: true,
            enabled: !widget.busy,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            maxLength: ApiConfig.playTesterPasswordLength,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: VlColors.text,
              fontSize: 22,
              letterSpacing: 6,
              fontWeight: FontWeight.w700,
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••••••',
              hintStyle: TextStyle(
                color: VlColors.hint.withValues(alpha: 0.7),
                letterSpacing: 6,
              ),
              errorText: _error,
              filled: true,
              fillColor: VlColors.secondaryBg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: VlColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: VlColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: VlColors.accentGreen),
              ),
            ),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(
                ApiConfig.playTesterPasswordLength,
              ),
            ],
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: widget.busy ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: VlColors.accentGreen,
              foregroundColor: Colors.black,
              disabledBackgroundColor: VlColors.accentGreen,
              disabledForegroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: widget.busy
                ? const _LoginBusyLabel(
                    label: 'Signing in…',
                    color: Colors.black,
                  )
                : const Text('Log in as a tester'),
          ),
          const Spacer(flex: 2),
        ],
      ),
    );
  }
}

class _LoginMark extends StatelessWidget {
  const _LoginMark();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Image.asset(
        'assets/branding/vector_logo.png',
        width: 168,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

class _LoginBusyLabel extends StatelessWidget {
  const _LoginBusyLabel({
    super.key,
    required this.label,
    this.color = Colors.white,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: color),
        ),
        const SizedBox(width: 10),
        Text(label),
      ],
    );
  }
}
