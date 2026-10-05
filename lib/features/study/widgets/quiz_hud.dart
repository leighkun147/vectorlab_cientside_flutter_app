import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/vl_colors.dart';
import '../../../data/api_client.dart';
import '../../../data/telegram_share.dart';
import '../../../models/question.dart';
import '../../../models/study_models.dart';
import '../../../state/app_controller.dart';
import 'practice_question.dart';

/// Mirrors TMA `QuizHUD.jsx` for study/vault (practice mode).
class QuizHud extends ConsumerStatefulWidget {
  const QuizHud({super.key, this.onFinish});

  final VoidCallback? onFinish;

  @override
  ConsumerState<QuizHud> createState() => _QuizHudState();
}

class _QuizHudState extends ConsumerState<QuizHud> {
  late DateTime _questionStarted;
  bool _sharing = false;

  Future<void> _shareQuestion(VlQuestion q) async {
    if (_sharing) return;
    final app = ref.read(appControllerProvider);
    final d1Id = q.questionId.trim();
    if (!app.isAuthenticated) {
      await app.requestSignIn();
      return;
    }
    if (d1Id.isEmpty) {
      app.showToast('This question cannot be shared', type: ToastType.error);
      return;
    }
    setState(() => _sharing = true);
    final topic = q.topic;
    try {
      final card = await ref.read(apiClientProvider).createQuestionShareCard({
        'questionId': d1Id,
        'topic': topic,
        'subject': q.subject,
        'chapter': q.chapter,
        'subChapter': q.subChapter,
        'grade': q.grade ?? app.userProfile.grade,
        'ownerName': app.userProfile.name,
        'question': {
          'id': d1Id,
          'question_id_on_db': d1Id,
        },
      });
      await openWorkerTelegramShare(
        card,
        fallbackText: 'A VectorLab question',
      );
    } catch (e) {
      app.showToast(
        e is ApiException ? e.message : 'Could not share this question',
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _questionStarted = DateTime.now();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    if (app.quizQuestions.isEmpty ||
        app.quizCurrentIndex >= app.quizQuestions.length) {
      return const SizedBox.shrink();
    }

    final q = app.quizQuestions[app.quizCurrentIndex];
    final sessionTotal = app.quizSessionLength;
    final progress =
        sessionTotal > 0 ? ((app.quizCurrentIndex + 1) / sessionTotal) : 0.0;
    final isLast = app.quizCurrentIndex >= sessionTotal - 1;
    final isStudy = app.quizType == QuizType.sprint ||
        app.quizType == QuizType.vault;
    final answeredCount = app.sessionAnswerLog.length;

    // Reset timer when index changes via listen
    ref.listen(appControllerProvider, (prev, next) {
      if (prev?.quizCurrentIndex != next.quizCurrentIndex) {
        _questionStarted = DateTime.now();
      }
    });

    return Column(
      children: [
        // Sticky header
        Container(
          color: VlColors.background,
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  minHeight: 4,
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  color: isStudy ? VlColors.accentGreen : VlColors.accentBlue,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${app.quizCurrentIndex + 1}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: VlColors.text,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        TextSpan(
                          text: ' / $sessionTotal',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: VlColors.hint,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${app.quizScore} XP',
                    style: const TextStyle(
                      fontSize: 12,
                      color: VlColors.hint,
                    ),
                  ),
                  if (app.quizIsLocked && isStudy) ...[
                    const SizedBox(width: 12),
                    Text(
                      '$answeredCount/$sessionTotal done',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: VlColors.accentGreen,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  IconButton(
                    tooltip: 'Share question',
                    onPressed: _sharing ? null : () => _shareQuestion(q),
                    icon: Icon(
                      Icons.ios_share,
                      size: 18,
                      color: _sharing ? VlColors.hint : VlColors.accentBlue,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 8),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: PracticeQuestion(
                key: ValueKey(q.id),
                question: q,
                selectedIndex: app.quizSelectedOption,
                isLocked: app.quizIsLocked,
                onSelect: (idx) => _handleSelect(idx, q),
              ),
            ),
          ),
        ),
        if (app.quizType == QuizType.battle &&
            (app.activeChallengeCode ?? '').isNotEmpty)
          _ChallengeCodeStrip(code: app.activeChallengeCode!),
        // Action bar
        Container(
          color: VlColors.background,
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Row(
            children: [
              _BarButton(
                label: 'Prev',
                icon: Icons.chevron_left,
                enabled: app.quizCurrentIndex > 0,
                onTap: () =>
                    ref.read(appControllerProvider).prevQuestion(),
              ),
              if (answeredCount > 0 && !isLast && isStudy) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _BarButton(
                    label: 'Finish',
                    filled: false,
                    onTap: () => ref
                        .read(appControllerProvider)
                        .finishStudySession(),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: _BarButton(
                  label: isLast ? 'Finish session' : 'Next',
                  icon: isLast ? null : Icons.chevron_right,
                  iconTrailing: true,
                  filled: true,
                  onTap: () {
                    if (isLast) {
                      ref.read(appControllerProvider).finishStudySession();
                      widget.onFinish?.call();
                    } else {
                      ref.read(appControllerProvider).nextQuestion();
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _handleSelect(int idx, VlQuestion q) {
    final app = ref.read(appControllerProvider);
    if (app.quizIsLocked) return;

    app.selectOption(idx);
    final elapsed =
        DateTime.now().difference(_questionStarted).inMilliseconds / 1000.0;
    final isCorrect = idx == q.correctAnswerIndex;

    if (isCorrect) {
      app.showToast('Correct · +10 XP');
      app.removeFromVault(q.id);
    } else {
      app.addToVault(q);
    }

    app.lockAnswer(
      isCorrect: isCorrect,
      elapsed: elapsed,
      questionId: q.id,
      topic: q.topic,
      subject: q.subject,
      selectedIndex: idx,
      correctIndex: q.correctAnswerIndex,
    );
  }
}

class _ChallengeCodeStrip extends ConsumerWidget {
  const _ChallengeCodeStrip({required this.code});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: VlColors.accentBlue.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: code));
            ref.read(appControllerProvider).showToast('Challenge code copied');
          },
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.tag, size: 14, color: VlColors.accentBlue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Code $code · tap to copy & challenge friends',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: VlColors.text,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.copy, size: 14, color: VlColors.accentBlue),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.enabled = true,
    this.filled = false,
    this.iconTrailing = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool enabled;
  final bool filled;
  final bool iconTrailing;

  @override
  Widget build(BuildContext context) {
    final bg = filled
        ? VlColors.accentGreen
        : Colors.white.withValues(alpha: enabled ? 0.05 : 0.03);
    final fg = filled
        ? Colors.black
        : (enabled ? VlColors.text : VlColors.hint);
    final border = filled
        ? VlColors.accentGreen
        : Colors.white.withValues(alpha: enabled ? 0.1 : 0.05);

    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null && !iconTrailing) ...[
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 2),
        ],
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
        ),
        if (icon != null && iconTrailing) ...[
          const SizedBox(width: 2),
          Icon(icon, size: 16, color: fg),
        ],
      ],
    );

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            child: filled ? Center(child: child) : child,
          ),
        ),
      ),
    );
  }
}
