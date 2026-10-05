import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/vl_colors.dart';
import '../../core/time/ethiopian_time.dart';
import '../../widgets/analog_minute_clock.dart';

const defaultStartMinutes = 0;
const defaultDurationMinutes = 15;

Duration startDelay(int startMinutes) {
  final m = startMinutes.clamp(0, 60);
  if (m == 0) return const Duration(seconds: 10);
  return Duration(minutes: m);
}

String startLabel(int startMinutes) {
  final m = startMinutes.clamp(0, 60);
  if (m == 0) return 'NOW';
  if (m == 1) return 'AFTER 1 MINUTE';
  return 'AFTER $m MINUTES';
}

String durationLabel(int durationMinutes) {
  final m = durationMinutes.clamp(1, 60);
  if (m == 1) return '1 MINUTE';
  return '$m MINUTES';
}

/// TMA `ChallengeScheduleFields` — start dial then duration dial.
class ChallengeScheduleFields extends StatelessWidget {
  const ChallengeScheduleFields({
    super.key,
    required this.startMinutes,
    required this.durationMinutes,
    required this.onStartMinutes,
    required this.onDurationMinutes,
  });

  final int startMinutes;
  final int durationMinutes;
  final ValueChanged<int> onStartMinutes;
  final ValueChanged<int> onDurationMinutes;

  @override
  Widget build(BuildContext context) {
    final scheduledAt = DateTime.now().add(startDelay(startMinutes));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'When does it start?',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: VlColors.hint,
          ),
        ),
        const SizedBox(height: 10),
        _ClockCard(
          child: Column(
            children: [
              AnalogMinuteClock(
                value: startMinutes,
                min: 0,
                max: 60,
                accent: const Color(0xFFF97316),
                onChanged: (m) {
                  HapticFeedback.selectionClick();
                  onStartMinutes(m);
                },
              ),
              const SizedBox(height: 12),
              Text(
                startLabel(startMinutes),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  color: startMinutes == 0
                      ? VlColors.accentGreen
                      : VlColors.accentOrange,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                startMinutes == 0
                    ? 'Starts in ~10 seconds — time to enter the lobby'
                    : 'Scheduled start: ${formatToEthiopianTime(scheduledAt)}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, color: VlColors.hint),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'How long is the battle?',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: VlColors.hint,
          ),
        ),
        const SizedBox(height: 10),
        _ClockCard(
          child: Column(
            children: [
              AnalogMinuteClock(
                value: durationMinutes,
                min: 1,
                max: 60,
                accent: const Color(0xFF22C55E),
                onChanged: (m) {
                  HapticFeedback.selectionClick();
                  onDurationMinutes(m < 1 ? 1 : m);
                },
              ),
              const SizedBox(height: 12),
              Text(
                durationLabel(durationMinutes),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  color: VlColors.accentGreen,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'How long players get once the battle starts',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, color: VlColors.hint),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ClockCard extends StatelessWidget {
  const _ClockCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.07),
            Colors.white.withValues(alpha: 0.02),
          ],
        ),
      ),
      child: child,
    );
  }
}
