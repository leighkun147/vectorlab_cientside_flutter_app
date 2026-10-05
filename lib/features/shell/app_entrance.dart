import 'package:flutter/material.dart';

import '../../core/theme/vl_colors.dart';

/// One short open: the mark settles, a line draws, the name appears.
/// Stays until [readyToLeave], then fades. No looping work.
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
      duration: const Duration(milliseconds: 1400),
    )..forward();
    _leave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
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
        final logoT = Curves.easeOutCubic.transform((intro / 0.55).clamp(0.0, 1.0));
        final lineT = Curves.easeOut.transform(
          ((intro - 0.28) / 0.42).clamp(0.0, 1.0),
        );
        final wordT = Curves.easeOut.transform(
          ((intro - 0.48) / 0.38).clamp(0.0, 1.0),
        );
        final leave = Curves.easeIn.transform(_leave.value);

        return IgnorePointer(
          ignoring: leave > 0.85,
          child: Opacity(
            opacity: 1 - leave,
            child: ColoredBox(
              color: const Color(0xFF020514),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Opacity(
                      opacity: logoT,
                      child: Transform.translate(
                        offset: Offset(0, (1 - logoT) * 12),
                        child: Transform.scale(
                          scale: 0.86 + (0.14 * logoT),
                          child: Image.asset(
                            'assets/branding/vector_logo.png',
                            width: 196,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      height: 2,
                      width: 18 + (64 * lineT),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFFFFFFF),
                            Color(0xFF6CB6FF),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Opacity(
                      opacity: wordT,
                      child: const Text(
                        'VectorLab',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: VlColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
