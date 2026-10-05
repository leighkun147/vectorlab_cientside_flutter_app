import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/vl_colors.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../../widgets/vl_press_scale.dart';

/// Force-join copy is always Amharic, matching the Mini App gate.
class ChannelJoinGate extends ConsumerStatefulWidget {
  const ChannelJoinGate({super.key});

  @override
  ConsumerState<ChannelJoinGate> createState() => _ChannelJoinGateState();
}

class _ChannelJoinGateState extends ConsumerState<ChannelJoinGate> {
  bool _checking = false;

  Future<void> _join() async {
    final app = ref.read(appControllerProvider);
    final url = await app.prepareChannelJoinUrl();
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _confirm() async {
    if (_checking) return;
    setState(() => _checking = true);
    final app = ref.read(appControllerProvider);
    try {
      final joined = await app.confirmChannelJoined();
      if (!joined) {
        app.showToast(
          'አሁንም በቻናሉ ውስጥ አላየንዎትም። ይቀላቀሉ፣ ከዚያ «ተቀላቅያለሁ»ን ይጫኑ።',
          type: ToastType.error,
        );
      }
    } catch (e) {
      app.showToast(
        'Could not verify channel membership.',
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.55),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 352),
          child: Material(
            color: const Color(0xFF12161C),
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'ለእርስዎ ብቻ',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: VlColors.accentGreen,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'አዳዲስ የመማሪያ ማቴሪያሎች ወዲያውኑ ይድረስዎ!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: VlColors.text,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'የተሻለ ለመማር እና አዳዲስ ማቴሪያሎች በፍጥነት እንዲደርስዎ የ VectorLabs Ethio ቻናል አባል ይሁኑ። እድገትዎ ደህንነቱ የተጠበቀ ነው።',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.65,
                      color: VlColors.hint,
                    ),
                  ),
                  const SizedBox(height: 22),
                  VlPressScale(
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: VlColors.accentGreen,
                          foregroundColor: const Color(0xFF0A0F0C),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: _join,
                        child: const Text(
                          'ቻናል ይቀላቀሉ',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  VlPressScale(
                    enabled: !_checking,
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _checking ? null : _confirm,
                        child: Text(_checking ? 'በመፈተሽ ላይ…' : 'ተቀላቅያለሁ'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
