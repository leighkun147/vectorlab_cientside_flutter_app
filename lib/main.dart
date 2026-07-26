import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/vl_theme.dart';
import 'features/auth/login_screen.dart';
import 'features/shell/app_shell.dart';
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
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(appControllerProvider).bootstrap());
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
