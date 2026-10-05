import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';

/// Same gate as the Mini App: the row is still there for 30 days.
class AccountRestoreGate extends ConsumerStatefulWidget {
  const AccountRestoreGate({super.key});

  @override
  ConsumerState<AccountRestoreGate> createState() => _AccountRestoreGateState();
}

class _AccountRestoreGateState extends ConsumerState<AccountRestoreGate> {
  bool _restoring = false;

  Future<void> _continue() async {
    if (_restoring) return;
    setState(() => _restoring = true);
    final app = ref.read(appControllerProvider);
    try {
      await app.restoreDeletedAccount();
    } catch (e) {
      app.showToast(
        e.toString().isEmpty ? 'Could not restore account' : '$e',
        type: ToastType.error,
      );
      if (mounted) setState(() => _restoring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: VlColors.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'You deleted your account',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: VlColors.text,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'This profile stays hidden for 30 days. Continue to restore the same name, progress, and credits. A new signup, and a new credit grant, waits until those 30 days are over.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: VlColors.hint,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _restoring ? null : _continue,
                  child: Text(_restoring ? 'Restoring…' : 'Continue'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
