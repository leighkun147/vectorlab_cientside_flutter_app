import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Mini App `whileTap={{ scale: 0.98 }}`. Scales on pointer down and does not
/// steal the child's tap.
class VlPressScale extends StatefulWidget {
  const VlPressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = 0.98,
    this.haptic = true,
  });

  final Widget child;
  final bool enabled;
  final double scale;
  final bool haptic;

  @override
  State<VlPressScale> createState() => _VlPressScaleState();
}

class _VlPressScaleState extends State<VlPressScale> {
  bool _down = false;

  void _setDown(bool down) {
    if (!widget.enabled) {
      if (_down) setState(() => _down = false);
      return;
    }
    if (_down == down) return;
    setState(() => _down = down);
    if (down && widget.haptic) {
      HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enabled ? (_) => _setDown(true) : null,
      onPointerUp: (_) => _setDown(false),
      onPointerCancel: (_) => _setDown(false),
      child: AnimatedScale(
        scale: _down && widget.enabled ? widget.scale : 1,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
