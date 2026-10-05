import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/api_config.dart';
import '../../core/theme/vl_colors.dart';

/// Same policy the Mini App shows, plus the Android app and the public URL
/// Play Console requires.
class PrivacyPolicyView extends StatelessWidget {
  const PrivacyPolicyView({super.key, required this.onBack});

  final VoidCallback onBack;

  static const _sections = <_PolicySection>[
    _PolicySection(
      title: '1. Who we are',
      body:
          'VectorLab is a gamified exam-preparation app operated by VectorLabs Technologies. It helps Ethiopian high-school students (typically Grades 9–12) practice through study sessions, exams, head-to-head battles, challenges, olympiads, and rankings. This policy covers the Telegram Mini App, the VectorLab Android app, and our related Telegram bots.',
    ),
    _PolicySection(
      title: '2. Telegram',
      body:
          'Telegram is a separate service. We only control data you give VectorLab, data Telegram shares for login, and learning data we create (XP, streaks, quiz results). Your Telegram account itself stays with Telegram.',
    ),
    _PolicySection(
      title: '3. Information we collect',
      body:
          'Account: Telegram user ID, username, display name, and profile fields you enter (name, grade, gender, school, region, Ethiopian phone number).\n\nLearning: quiz and exam activity, challenges, head-to-head and olympiad results, XP, streaks, achievements, credits, and questions you save on this device.\n\nPayments: if you send a Pro receipt to the support bot, we store review metadata. Receipt images stay on Telegram.\n\nTechnical: login tokens, request timing, and rate-limit counters. The Android app keeps pending progress on the device until profile sync.\n\nWe do not sell student contact lists or build advertising profiles.',
    ),
    _PolicySection(
      title: '4. How we use it',
      body:
          'To sign you in, deliver study and competition features, show leaderboards, run credits and Pro status, send bot messages, review support requests, and keep the service secure. Rankings and credit deductions are automatic and do not decide government exam eligibility.',
    ),
    _PolicySection(
      title: '5. Who we share it with',
      body:
          'We do not sell personal data. Processors: Cloudflare (API, database, content storage), Telegram (login and bot messages), and ranking infrastructure used by the same backend. Leaderboards show display name and score-related fields to other students.',
    ),
    _PolicySection(
      title: '6. Security',
      body:
          'Traffic uses HTTPS. The Android app stores the login token in secure device storage. Pending stats stay on the phone until a profile sync.',
    ),
    _PolicySection(
      title: '7. Account deletion',
      body:
          'In the Android app: Profile → Account Settings & Privacy → Delete account. The profile is hidden immediately and this phone is signed out. Quiz history, XP, streaks, and battle records are purged after 30 days. Signing in again during those 30 days restores the same account. This does not delete your Telegram account.\n\nIf you cannot open the app, use the public deletion page or message the support bot with your Telegram username and “delete my VectorLab account”. We confirm it is your account before we delete it.',
    ),
    _PolicySection(
      title: '8. Students',
      body:
          'VectorLab is for secondary-school exam prep. It is not directed at children under 13. A parent or school can ask the support bot to review or delete a student’s VectorLab data.',
    ),
    _PolicySection(
      title: '9. Contact',
      body:
          'Support bot: https://t.me/Vectorlabs_admin_bot\nMain bot: https://t.me/VectorLabEthiopiaBot\nOperator: VectorLabs Technologies\nEffective date: 4 October 2026 (Android app added to the 29 July 2026 policy).',
    ),
  ];

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VlColors.background,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Back'),
                style: TextButton.styleFrom(foregroundColor: VlColors.accentGreen),
              ),
            ),
            const Text(
              'Privacy Policy',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: VlColors.text,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'VectorLab · VectorLabs Technologies',
              style: TextStyle(fontSize: 12, color: VlColors.hint),
            ),
            const SizedBox(height: 16),
            for (final section in _sections) ...[
              Text(
                section.title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: VlColors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                section.body,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: VlColors.hint,
                ),
              ),
              const SizedBox(height: 16),
            ],
            FilledButton(
              onPressed: () => _open(ApiConfig.privacyPolicyUrl),
              child: const Text('Open policy on the web'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _open(ApiConfig.accountDeletionUrl),
              child: const Text('Request deletion on the web'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PolicySection {
  const _PolicySection({required this.title, required this.body});

  final String title;
  final String body;
}
