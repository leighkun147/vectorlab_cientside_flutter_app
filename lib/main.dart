import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/vl_theme.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/telegram_login_launch.dart';
import 'features/shell/app_entrance.dart';
import 'features/shell/app_shell.dart';
import 'models/study_models.dart';
import 'state/app_controller.dart';
import 'widgets/toast_overlay.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  ErrorWidget.builder = (details) {
    return Material(
      color: const Color(0xFF000000),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'UI error:\n${details.exceptionAsString()}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFFF9500), fontSize: 12),
          ),
        ),
      ),
    );
  };
  runApp(const ProviderScope(child: VectorLabApp()));
}

class VectorLabApp extends ConsumerStatefulWidget {
  const VectorLabApp({super.key});

  @override
  ConsumerState<VectorLabApp> createState() => _VectorLabAppState();
}

class _VectorLabAppState extends ConsumerState<VectorLabApp> {
  StreamSubscription<Uri>? _linkSub;
  final _appLinks = AppLinks();
  String? _lastHandledAuthToken;

  @override
  void initState() {
    super.initState();
    // Bootstrap before deep links so a cold-start auth callback cannot race
    // an old token restore.
    unawaited(_startAuthPipeline());
  }

  Future<void> _startAuthPipeline() async {
    await ref.read(appControllerProvider).bootstrap();
    await _listenAuthLinks();
  }

  Future<void> _listenAuthLinks() async {
    // app_links deep-link stream is unreliable / unnecessary on Flutter web.
    if (kIsWeb) return;
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) await _handleAuthUri(initial);
    } catch (_) {}
    _linkSub = _appLinks.uriLinkStream.listen(_handleAuthUri);
  }

  Future<void> _handleAuthUri(Uri uri) async {
    // ignore: avoid_print
    print('[VL] auth uri: $uri');
    if (uri.scheme != 'vectorlab' || uri.host != 'auth-callback') return;
    // Drop the Custom Tab immediately so boot can finish on this screen.
    unawaited(telegramLoginLauncher.close());
    final token = uri.queryParameters['token'];
    if (token == null || token.isEmpty) {
      ref.read(appControllerProvider).cancelTelegramLogin();
      ref
          .read(appControllerProvider)
          .showToast('Login cancelled or incomplete', type: ToastType.error);
      return;
    }
    // Android often delivers the same cold-start URI twice.
    if (token == _lastHandledAuthToken) {
      // ignore: avoid_print
      print('[VL] auth uri deduped');
      return;
    }
    _lastHandledAuthToken = token;

    final app = ref.read(appControllerProvider);
    final isNewUserParam =
        uri.queryParameters['isNewUser'] ?? uri.queryParameters['is_new_user'];
    final isFirstTimeParam =
        uri.queryParameters['is_first_time'] ??
        uri.queryParameters['isFirstTime'];
    try {
      final uname = uri.queryParameters['username']?.trim();
      final tgDisplayName = () {
        final fromName = uri.queryParameters['name']?.trim() ?? '';
        if (fromName.isNotEmpty) return fromName;
        final first = uri.queryParameters['first_name']?.trim() ?? '';
        final last = uri.queryParameters['last_name']?.trim() ?? '';
        return '$first $last'.trim();
      }();

      // ignore: avoid_print
      print(
        '[VL] accepting token len=${token.length} uid=${uri.queryParameters['uid']} '
        'username=$uname name=$tgDisplayName isNewUser=$isNewUserParam',
      );
      await app.acceptAuthResponse({
        'token': token,
        'uid': uri.queryParameters['uid'],
        'username': uname,
        'name': tgDisplayName,
        'isNewUser': isNewUserParam,
        'pending': uri.queryParameters['pending'],
      });

      // Deep-link carries Telegram identity immediately (before boot GET).
      app.applyTelegramIdentity(username: uname, displayName: tgDisplayName);

      try {
        final isNewUserHint =
            _truthy(isNewUserParam) || _truthy(isFirstTimeParam);
        await app.hydrateFromBootAfterLogin(
          isNewUserHint: isNewUserHint ? true : null,
          telegramUsername: uname,
          telegramDisplayName: tgDisplayName,
        );
        // ignore: avoid_print
        print(
          '[VL] signed in canEnter=${app.canEnterApp} '
          'name=${app.userProfile.name} uid=${app.userUid}',
        );
        app.showToast('Signed in with Telegram');
      } catch (e) {
        // ignore: avoid_print
        print('[VL] boot after login: $e');
        await app.abortAuthHydration(
          'Could not load your account. Try signing in again.',
        );
      }
    } catch (e, st) {
      // ignore: avoid_print
      print('[VL] acceptAuth failed: $e\n$st');
      app.cancelTelegramLogin();
      await app.abortAuthHydration('Login failed: $e');
    }
  }

  static bool _truthy(dynamic v) {
    if (v == true) return true;
    if (v == false || v == null) return false;
    if (v is num) return v != 0;
    final s = v.toString().trim().toLowerCase();
    return s == '1' || s == 'true' || s == 'yes';
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep MaterialApp.home stable — swapping `home` on Flutter web can leave
    // a blank canvas after login/demo transitions.
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'VectorLab',
      theme: VlTheme.dark(),
      home: const _AppRoot(),
    );
  }
}

/// Short fade so login does not hard-cut into the shell.
class _ShellEnter extends StatefulWidget {
  const _ShellEnter({required this.child});

  final Widget child;

  @override
  State<_ShellEnter> createState() => _ShellEnterState();
}

class _ShellEnterState extends State<_ShellEnter> {
  double _opacity = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _opacity = 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _opacity,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      child: widget.child,
    );
  }
}

class _AppRoot extends ConsumerStatefulWidget {
  const _AppRoot();

  @override
  ConsumerState<_AppRoot> createState() => _AppRootState();
}

class _AppRootState extends ConsumerState<_AppRoot> {
  bool _wasInApp = false;
  bool _blockLoginHits = false;
  bool _entranceGone = false;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    final ready = app.bootstrapped;

    ref.listen<AppController>(appControllerProvider, (prev, next) {
      final nowIn = next.canEnterApp;
      if (_wasInApp && !nowIn) {
        // Keep login non-interactive for one frame after shell removal so the
        // exiting pointer cannot land on demo / Telegram buttons.
        setState(() => _blockLoginHits = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Future<void>.delayed(const Duration(milliseconds: 400), () {
            if (mounted) setState(() => _blockLoginHits = false);
          });
        });
      }
      _wasInApp = nowIn;
    });

    // Keep LoginScreen mounted (disposing it blanks some Mali GPUs), but ignore
    // hits while the shell is up / briefly after exit.
    // PopScope: system back must NEVER pop the root route onto LoginScreen.
    return PopScope(
      canPop: !app.canEnterApp,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (!app.canEnterApp) return;
        app.handleAndroidBack();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!ready)
            const ColoredBox(color: Color(0xFF020514))
          else ...[
            IgnorePointer(
              ignoring: app.canEnterApp || _blockLoginHits,
              child: const LoginScreen(),
            ),
            if (app.canEnterApp) const _ShellEnter(child: AppShell()),
            const ToastOverlay(),
          ],
          if (!_entranceGone)
            AppEntrance(
              key: const ValueKey('vl-entrance'),
              readyToLeave: ready,
              onFinished: () {
                if (mounted) setState(() => _entranceGone = true);
              },
            ),
        ],
      ),
    );
  }
}
