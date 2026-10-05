import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/vl_colors.dart';

double _span(double t, double start, double end, Curve curve) {
  if (t <= start) return curve.transform(0);
  if (t >= end) return curve.transform(1);
  return curve.transform((t - start) / (end - start));
}

/// UFC-style face-off shown once a rival is paired. Mirrors the TMA match card.
class H2hMatchFound extends StatefulWidget {
  const H2hMatchFound({
    super.key,
    required this.youName,
    required this.rivalName,
    required this.rivalGradeLabel,
    required this.detail,
    required this.busy,
    required this.onStart,
    required this.onCancel,
  });

  final String youName;
  final String rivalName;
  final String rivalGradeLabel;
  final String detail;
  final bool busy;
  final VoidCallback onStart;
  final VoidCallback onCancel;

  @override
  State<H2hMatchFound> createState() => _H2hMatchFoundState();
}

class _H2hMatchFoundState extends State<H2hMatchFound>
    with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _enter.dispose();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AnimatedBuilder(
          animation: Listenable.merge([_enter, _glow]),
          builder: (context, _) {
            final t = _enter.value;
            final youP = _span(t, 0.05, 0.62, Curves.easeOutBack);
            final rivalP = _span(t, 0.12, 0.70, Curves.easeOutBack);
            final vsP = _span(t, 0.28, 0.78, Curves.elasticOut);
            final ruleP = _span(t, 0.50, 0.85, Curves.easeOut);
            final titleP = _span(t, 0.12, 0.45, Curves.easeOut);
            final captionP = _span(t, 0.55, 0.90, Curves.easeOut);
            final youSlide = -88 * (1 - youP);
            final rivalSlide = 88 * (1 - rivalP);
            return Container(
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF1A1028), Color(0xFF12181F), Color(0xFF0C1016)],
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Opacity(
                        opacity: 0.25 + (_glow.value * 0.2),
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(-0.6, -0.1),
                              radius: 0.9,
                              colors: [Color(0x5922C55E), Color(0x00000000)],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: Opacity(
                        opacity: 0.25 + ((1 - _glow.value) * 0.2),
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(0.6, -0.1),
                              radius: 0.9,
                              colors: [Color(0x593B82F6), Color(0x00000000)],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 22, 12, 18),
                      child: Column(
                        children: [
                          Opacity(
                            opacity: titleP.clamp(0.0, 1.0),
                            child: Transform.translate(
                              offset: Offset(0, (1 - titleP.clamp(0.0, 1.0)) * -8),
                              child: const Text(
                                'MATCH FOUND',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 3.2,
                                  color: VlColors.accentOrange,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Transform.translate(
                                  offset: Offset(youSlide, 0),
                                  child: Opacity(
                                    opacity: youP.clamp(0.0, 1.0),
                                    child: _Fighter(
                                      name: widget.youName,
                                      caption: 'You',
                                      subcaption: widget.youName == 'You'
                                          ? null
                                          : widget.youName,
                                      captionColor: VlColors.accentGreen,
                                      ring: VlColors.accentGreen,
                                    ),
                                  ),
                                ),
                                ),
                              ),
                              SizedBox(
                                width: 56,
                                child: Transform.rotate(
                                  angle: -0.12 * (1 - vsP.clamp(0.0, 1.0)) * math.pi,
                                  child: Transform.scale(
                                    scale: vsP.clamp(0.0, 1.2),
                                    child: Column(
                                      children: [
                                        const Text(
                                          'VS',
                                          style: TextStyle(
                                            fontSize: 26,
                                            fontWeight: FontWeight.w900,
                                            fontStyle: FontStyle.italic,
                                            color: Colors.white,
                                            shadows: [
                                              Shadow(
                                                color: Color(0xB3FF6432),
                                                blurRadius: 12,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Transform.scale(
                                          scaleX: ruleP.clamp(0.0, 1.0),
                                          child: Container(
                                            height: 2,
                                            width: 40,
                                            color: VlColors.accentOrange,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: Transform.translate(
                                  offset: Offset(rivalSlide, 0),
                                  child: Opacity(
                                    opacity: rivalP.clamp(0.0, 1.0),
                                    child: _Fighter(
                                      name: widget.rivalName,
                                      caption: '@${widget.rivalName}',
                                      subcaption: widget.rivalGradeLabel,
                                      captionColor: VlColors.accentBlue,
                                      ring: VlColors.accentBlue,
                                    ),
                                  ),
                                ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Opacity(
                            opacity: captionP.clamp(0.0, 1.0),
                            child: Text(
                              widget.detail,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 11,
                                color: VlColors.hint,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: widget.busy ? null : widget.onStart,
            style: FilledButton.styleFrom(
              backgroundColor: VlColors.accentGreen,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: widget.busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.black,
                    ),
                  )
                : const Icon(Icons.sports_martial_arts, size: 18),
            label: Text(
              widget.busy ? 'Preparing arena…' : 'Start Battle',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ),
        TextButton(
          onPressed: widget.onCancel,
          child: const Text('Cancel', style: TextStyle(color: VlColors.hint)),
        ),
      ],
    );
  }
}

/// End-of-duel verdict. Win, loss, and draw each play a different motion.
class H2hVerdict extends StatefulWidget {
  const H2hVerdict({
    super.key,
    required this.draw,
    required this.won,
    required this.youScore,
    required this.rivalScore,
    required this.youName,
    required this.rivalName,
    required this.onExit,
    this.actionLabel = 'Back to hub',
  });

  final bool draw;
  final bool won;
  final int youScore;
  final int rivalScore;
  final String youName;
  final String rivalName;
  final VoidCallback onExit;
  final String actionLabel;

  @override
  State<H2hVerdict> createState() => _H2hVerdictState();
}

class _H2hVerdictState extends State<H2hVerdict>
    with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    if (widget.draw) {
      HapticFeedback.selectionClick();
    } else if (widget.won) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.heavyImpact();
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.draw
        ? VlColors.accentOrange
        : (widget.won ? VlColors.accentGreen : VlColors.accentRed);
    final title = widget.draw ? 'Draw' : (widget.won ? 'Victory' : 'Defeat');
    final icon = widget.draw
        ? Icons.handshake_outlined
        : (widget.won ? Icons.emoji_events : Icons.flag_outlined);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: AnimatedBuilder(
          animation: Listenable.merge([_enter, _glow]),
          builder: (context, _) {
            final t = _enter.value;
            final youP = _span(t, 0.0, 0.5, Curves.easeOutBack);
            final rivalP = _span(t, 0.08, 0.55, Curves.easeOutBack);
            final badgeP = _span(t, 0.28, 0.78, Curves.elasticOut);
            final scoreT = _span(t, 0.45, 0.9, Curves.easeOutCubic);
            final actionsP = _span(t, 0.7, 1, Curves.easeOut);
            final shownYou = (widget.youScore * scoreT.clamp(0.0, 1.0)).round();
            final shownRival =
                (widget.rivalScore * scoreT.clamp(0.0, 1.0)).round();
            final shake = widget.won || widget.draw
                ? 0.0
                : math.sin(t * math.pi * 6) * (1 - t) * 10;
            final youScale = widget.draw
                ? 1.0
                : (widget.won ? 1.0 + (_glow.value * 0.06) : 0.92);
            final rivalScale = widget.draw
                ? 1.0
                : (widget.won ? 0.92 : 1.0 + (_glow.value * 0.06));
            final youOpacity = widget.draw || widget.won ? 1.0 : 0.55;
            final rivalOpacity = widget.draw || !widget.won ? 1.0 : 0.55;
            final youSlide = -96 * (1 - youP);
            final rivalSlide = 96 * (1 - rivalP);

            return Column(
              children: [
                Transform.translate(
                  offset: Offset(shake, 0),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 22, 12, 20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: color.withValues(alpha: 0.35)),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          color.withValues(alpha: 0.22),
                          const Color(0xFF12181F),
                          const Color(0xFF0C1016),
                        ],
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                            color: color,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Transform.translate(
                                offset: Offset(youSlide, 0),
                                child: Opacity(
                                  opacity: youOpacity,
                                  child: Transform.scale(
                                    scale: youScale,
                                    child: _Fighter(
                                      name: widget.youName,
                                      caption: 'You',
                                      captionColor: widget.won || widget.draw
                                          ? VlColors.accentGreen
                                          : VlColors.hint,
                                      ring: VlColors.accentGreen,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 88,
                              child: Transform.scale(
                                scale: badgeP.clamp(0.0, 1.35),
                                child: Column(
                                  children: [
                                    Icon(icon, color: color, size: 34),
                                    const SizedBox(height: 6),
                                    Text(
                                      '$shownYou – $shownRival',
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w900,
                                        color: VlColors.text,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              child: Transform.translate(
                                offset: Offset(rivalSlide, 0),
                                child: Opacity(
                                  opacity: rivalOpacity,
                                  child: Transform.scale(
                                    scale: rivalScale,
                                    child: _Fighter(
                                      name: widget.rivalName,
                                      caption: '@${widget.rivalName}',
                                      captionColor: !widget.won || widget.draw
                                          ? VlColors.accentBlue
                                          : VlColors.hint,
                                      ring: VlColors.accentBlue,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.draw
                              ? 'Even match'
                              : (widget.won ? 'You took the duel' : 'Rival took the duel'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: VlColors.hint,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Opacity(
                  opacity: actionsP.clamp(0.0, 1.0),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: widget.onExit,
                      style: FilledButton.styleFrom(
                        backgroundColor: VlColors.accentGreen,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        widget.actionLabel,
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Fighter extends StatelessWidget {
  const _Fighter({
    required this.name,
    required this.caption,
    required this.captionColor,
    required this.ring,
    this.subcaption,
  });

  final String name;
  final String caption;
  final String? subcaption;
  final Color captionColor;
  final Color ring;

  @override
  Widget build(BuildContext context) {
    final cleaned = name.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final glyph = cleaned.isEmpty
        ? 'VL'
        : cleaned.substring(0, cleaned.length >= 2 ? 2 : 1).toUpperCase();
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: ring.withValues(alpha: 0.7), width: 2),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [VlColors.accentBlue, VlColors.accentGreen],
            ),
            boxShadow: [
              BoxShadow(
                color: ring.withValues(alpha: 0.35),
                blurRadius: 16,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            glyph,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: 0.6,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w900,
            color: captionColor,
          ),
        ),
        if (subcaption != null)
          Text(
            subcaption!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, color: VlColors.hint),
          ),
      ],
    );
  }
}

/// Question scoreboard. You is pinned to the left edge, the rival to the right.
class H2hScoreBar extends StatelessWidget {
  const H2hScoreBar({
    super.key,
    required this.youLabel,
    required this.youScore,
    required this.rivalLabel,
    required this.rivalScore,
    required this.centerLabel,
  });

  final String youLabel;
  final int youScore;
  final String rivalLabel;
  final int rivalScore;
  final String centerLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: SizedBox(
        height: 58,
        width: double.infinity,
        child: Stack(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: _ScoreEdge(
                label: youLabel,
                score: youScore,
                color: VlColors.accentGreen,
                alignEnd: false,
              ),
            ),
            Align(
              alignment: Alignment.center,
              child: Text(
                centerLabel,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: VlColors.hint,
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: _ScoreEdge(
                label: rivalLabel,
                score: rivalScore,
                color: VlColors.accentBlue,
                alignEnd: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreEdge extends StatelessWidget {
  const _ScoreEdge({
    required this.label,
    required this.score,
    required this.color,
    required this.alignEnd,
  });

  final String label;
  final int score;
  final Color color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: alignEnd ? TextAlign.right : TextAlign.left,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          '$score',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            height: 1.05,
            color: color,
          ),
        ),
      ],
    );
  }
}
