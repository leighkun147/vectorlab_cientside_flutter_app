import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/vl_theme.dart';
import 'features/auth/login_screen.dart';
import 'features/shell/app_shell.dart';
import 'models/study_models.dart';
import 'state/app_controller.dart';
import 'widgets/toast_overlay.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(appControllerProvider).bootstrap());
    _listenAuthLinks();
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
    final token = uri.queryParameters['token'];
    if (token == null || token.isEmpty) {
      ref.read(appControllerProvider).cancelTelegramLogin();
      ref.read(appControllerProvider).showToast(
            'Login cancelled or incomplete',
            type: ToastType.error,
          );
      return;
    }
    final app = ref.read(appControllerProvider);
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
        'username=$uname name=$tgDisplayName',
      );
      await app.acceptAuthResponse({
        'token': token,
        'session_id': uri.queryParameters['session_id'],
        'uid': uri.queryParameters['uid'],
        'username': uname,
        'name': tgDisplayName,
      });

      // Deep-link carries Telegram identity immediately (before profile GET).
      app.applyTelegramIdentity(
        username: uname,
        displayName: tgDisplayName,
      );

      try {
        final data = await ref.read(apiClientProvider).fetchProfile();
        final profile = data['profile'];
        if (profile is Map) {
          app.applyProfileFromApi(Map<String, dynamic>.from(profile));
          // Keep Telegram display name if server still has placeholder "Student".
          app.applyTelegramIdentity(
            username: uname,
            displayName: tgDisplayName,
          );
          final needs = await app.evaluateNeedsOnboardingPublic(
            isNewUser: false,
          );
          if (needs) {
            app.startOnboarding();
          } else {
            await app.finishOnboarding();
          }
        }
      } catch (e) {
        // ignore: avoid_print
        print('[VL] profile after login: $e');
      }
      // ignore: avoid_print
      print('[VL] signed in canEnter=${app.canEnterApp} name=${app.userProfile.name}');
      app.showToast('Signed in with Telegram');
    } catch (e, st) {
      // ignore: avoid_print
      print('[VL] acceptAuth failed: $e\n$st');
      app.cancelTelegramLogin();
      app.showToast('Login failed: $e', type: ToastType.error);
    }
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

class _AppRoot extends ConsumerStatefulWidget {
  const _AppRoot();

  @override
  ConsumerState<_AppRoot> createState() => _AppRootState();
}

class _AppRootState extends ConsumerState<_AppRoot> {
  bool _wasInApp = false;
  bool _blockLoginHits = false;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);

    if (!app.bootstrapped) {
      return const Scaffold(
        backgroundColor: Color(0xFF000000),
        body: Center(child: CircularProgressIndicator()),
      );
    }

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
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: app.canEnterApp || _blockLoginHits,
          child: const LoginScreen(),
        ),
        if (app.canEnterApp) const AppShell(),
        const ToastOverlay(),
      ],
    );
  }
}
