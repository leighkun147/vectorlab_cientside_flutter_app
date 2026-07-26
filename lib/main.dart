import 'dart:async';

import 'package:app_links/app_links.dart';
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
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) await _handleAuthUri(initial);
    } catch (_) {}
    _linkSub = _appLinks.uriLinkStream.listen(_handleAuthUri);
  }

  Future<void> _handleAuthUri(Uri uri) async {
    if (uri.scheme != 'vectorlab' || uri.host != 'auth-callback') return;
    final token = uri.queryParameters['token'];
    if (token == null || token.isEmpty) return;
    final app = ref.read(appControllerProvider);
    try {
      await app.acceptAuthResponse({
        'token': token,
        'session_id': uri.queryParameters['session_id'],
        'uid': uri.queryParameters['uid'],
      });
      try {
        final data = await ref.read(apiClientProvider).fetchProfile();
        final profile = data['profile'];
        if (profile is Map) {
          app.applyProfileFromApi(Map<String, dynamic>.from(profile));
        }
      } catch (_) {}
      app.showToast('Signed in with Telegram');
    } catch (e) {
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
    final app = ref.watch(appControllerProvider);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'VectorLab',
      theme: VlTheme.dark(),
      home: !app.bootstrapped
          ? const Scaffold(
              body: Center(
                child: CircularProgressIndicator(),
              ),
            )
          : app.canEnterApp
              ? const AppShell()
              : const Stack(
                  children: [
                    LoginScreen(),
                    ToastOverlay(),
                  ],
                ),
    );
  }
}
