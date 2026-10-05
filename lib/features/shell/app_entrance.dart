import 'package:flutter/material.dart';

import '../../core/theme/vl_colors.dart';

/// Quiet open. The mark sits in the same place as the login screen, then fades.
class AppEntrance extends StatefulWidget {
  const AppEntrance({
    super.key,
    required this.readyToLeave,
    required this.onFinished,
  });

  final bool readyToLeave;
  final VoidCallback onFinished;

  @override
  State<AppEntrance> createState() => _AppEntranceState();
}

class _AppEntranceState extends State<AppEntrance>
    with TickerProviderStateMixin {
  late final AnimationController _intro;
  late final AnimationController _leave;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    )..forward();
    _leave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _intro.addStatusListener((status) {
      if (status == AnimationStatus.completed) _maybeLeave();
    });
  }

  @override
  void didUpdateWidget(covariant AppEntrance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.readyToLeave && !oldWidget.readyToLeave) _maybeLeave();
  }

  void _maybeLeave() {
    if (_leaving || !widget.readyToLeave || !_intro.isCompleted) return;
    _leaving = true;
    _leave.forward().whenComplete(() {
      if (mounted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _intro.dispose();
    _leave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_intro, _leave]),
      builder: (context, _) {
        final intro = _intro.value;
        final logoT = Curves.easeOut.transform((intro / 0.62).clamp(0.0, 1.0));
        final wordT = Curves.easeOut.transform(
          ((intro - 0.28) / 0.55).clamp(0.0, 1.0),
        );
        final leave = Curves.easeIn.transform(_leave.value);

        return IgnorePointer(
          ignoring: leave > 0.85,
          child: Opacity(
            opacity: 1 - leave,
            child: ColoredBox(
              color: VlColors.background,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(flex: 3),
                      Center(
                        child: Opacity(
                          opacity: logoT,
                          child: Image.asset(
                            'assets/branding/vector_logo.png',
                            width: 168,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Opacity(
                        opacity: wordT,
                        child: const Text(
                          'VectorLab',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: VlColors.text,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ),
                      const Spacer(flex: 4),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
