import 'package:flutter/material.dart';

import '../../core/theme/vl_colors.dart';

/// Mirrors TMA `CreditUsageBar.jsx` — tier pool bar + grant footnote.
class CreditUsageBar extends StatelessWidget {
  const CreditUsageBar({super.key, required this.credits, this.maxWidth = 320});

  final Map<String, dynamic> credits;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tierLabel = (credits['tier_label'] ?? 'Free').toString();
    final tierLevel = (credits['tier_level'] ?? 'free').toString();
    final isPro = tierLevel == 'pro' || tierLabel == 'Pro';
    final grantWallet =
        (num.tryParse('${credits['grant_wallet'] ?? 0}') ?? 0).toInt().clamp(0, 1 << 30);
    final creditsBalance =
        (num.tryParse('${credits['credits_balance'] ?? 0}') ?? 0).toInt();
    final tierCredits = (num.tryParse(
              '${credits['tier_credits'] ?? creditsBalance}',
            ) ??
            0)
        .toInt()
        .clamp(0, 1 << 30);
    final allowance = (num.tryParse('${credits['allowance'] ?? 0}') ?? 0).toInt();
    final dailyAllowance =
        num.tryParse('${credits['daily_allowance'] ?? ''}');
    final total = (isPro
            ? allowance
            : (dailyAllowance?.toInt() ?? allowance))
        .clamp(0, 1 << 30);
    final remainingRaw = credits['remaining'];
    final remaining = remainingRaw != null
        ? (num.tryParse('$remainingRaw') ?? 0).toInt().clamp(0, 1 << 30)
        : (grantWallet + tierCredits);
    final scale = total > 0 ? total : 1;
    final serverPercent = num.tryParse('${credits['remaining_percent'] ?? ''}');
    final remainingPercent = serverPercent != null
        ? serverPercent.round().clamp(0, 100)
        : ((tierCredits / scale) * 100).round().clamp(0, 100);
    final barColor = isPro ? VlColors.accentGreen : VlColors.accentBlue;
    final tierColor = isPro ? VlColors.accentGreen : VlColors.hint;
    final resetAt = credits['reset_at']?.toString();
    final premiumEnd = credits['premium_reset_date']?.toString();

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                tierLabel.toUpperCase(),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: tierColor,
                ),
              ),
              const Spacer(),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$remaining',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: VlColors.text,
                        fontFamily: 'monospace',
                      ),
                    ),
                    TextSpan(
                      text: ' usable',
                      style: TextStyle(
                        fontSize: 10,
                        color: VlColors.hint.withValues(alpha: 0.6),
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 6,
              child: Stack(
                children: [
                  Container(color: Colors.white.withValues(alpha: 0.1)),
                  FractionallySizedBox(
                    widthFactor: remainingPercent / 100,
                    child: Container(color: barColor),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${isPro ? 'Monthly' : 'Daily'} $tierCredits/$scale'
                  '${grantWallet > 0 ? ' · grant $grantWallet' : ''}',
                  style: const TextStyle(fontSize: 9, color: VlColors.hint),
                ),
              ),
              Text(
                '$remainingPercent% of ${isPro ? 'month' : 'day'} left',
                style: const TextStyle(fontSize: 9, color: VlColors.hint),
              ),
            ],
          ),
          if (!isPro && resetAt != null && resetAt.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Daily pool resets at $resetAt',
                style: const TextStyle(fontSize: 9, color: VlColors.hint),
              ),
            ),
          if (isPro && premiumEnd != null && premiumEnd.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Pro ends $premiumEnd',
                style: const TextStyle(fontSize: 9, color: VlColors.hint),
              ),
            ),
        ],
      ),
    );
  }
}
