import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/exams_catalog_repository.dart';
import '../../data/question_pack_service.dart';
import '../../models/question.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../study/widgets/pack_loading_overlay.dart';
import 'widgets/exam_question_card.dart';

final examsCatalogProvider = FutureProvider<List<ExamCategory>>((ref) {
  return ExamsCatalogRepository().load();
});

/// Mirrors TMA `ExamsTab.jsx` — catalog → timed exam → review.
class ExamsTab extends ConsumerStatefulWidget {
  const ExamsTab({super.key});

  @override
  ConsumerState<ExamsTab> createState() => _ExamsTabState();
}

class _ExamsTabState extends ConsumerState<ExamsTab> {
  ExamCategory? _selectedCategory;
  Timer? _timer;
  String? _loadingId;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      ref.read(appControllerProvider).tickExamTimer();
      final app = ref.read(appControllerProvider);
      if (!app.examActive) _timer?.cancel();
    });
  }

  Future<void> _startBundle(ExamBundleInfo bundle) async {
    if (_loadingId != null) return;
    setState(() => _loadingId = bundle.id);
    final app = ref.read(appControllerProvider);
    app.setExamLoading(loading: true, label: bundle.title);

    try {
      final questions = await _loadExamQuestions(bundle);
      if (questions.isEmpty) {
        app.showToast('Exam pack not found. Try another exam.',
            type: ToastType.error);
        return;
      }
      final seconds = questions.length * 60;
      app.startExam(bundle.id, questions, seconds);
      _startTimer();
    } catch (e) {
      app.showToast('Could not load exam bundle. Check connection.',
          type: ToastType.error);
    } finally {
      if (mounted) setState(() => _loadingId = null);
      app.setExamLoading(loading: false);
    }
  }

  Future<List<VlQuestion>> _loadExamQuestions(ExamBundleInfo bundle) async {
    final packs = ref.read(questionPackServiceProvider);
    packs.authToken = ref.read(appControllerProvider).authToken;
    return packs.loadExamBundle(bundle.id, folder: bundle.folder);
  }

  String _formatTime(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);

    if (app.examActive) {
      return _ExamActiveView(
        formatTime: _formatTime,
        onFinish: () {
          _timer?.cancel();
          app.finishExam();
        },
      );
    }

    if (app.examShowReview) {
      return _ExamReviewView(formatTime: _formatTime);
    }

    final catalog = ref.watch(examsCatalogProvider);

    return Stack(
      children: [
        catalog.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: VlColors.accentGreen),
          ),
          error: (e, _) => Center(
            child: Text(
              'Could not load exams catalog.\n$e',
              textAlign: TextAlign.center,
              style: const TextStyle(color: VlColors.hint, fontSize: 13),
            ),
          ),
          data: (categories) {
            if (_selectedCategory != null) {
              return _CategoryBundles(
                category: _selectedCategory!,
                loadingId: _loadingId,
                onBack: () => setState(() => _selectedCategory = null),
                onStart: _startBundle,
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                const Text(
                  'Exams',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: VlColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Practice packs & timed mock exams',
                  style: TextStyle(fontSize: 12, color: VlColors.hint),
                ),
                const SizedBox(height: 16),
                for (final cat in categories) ...[
                  _CategoryCard(
                    category: cat,
                    onTap: () => setState(() => _selectedCategory = cat),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            );
          },
        ),
        if (app.examLoading)
          PackLoadingOverlay(label: app.examLoadingLabel),
      ],
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category, required this.onTap});

  final ExamCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VlColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: VlColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: VlColors.accentBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.assignment_outlined,
                    color: VlColors.accentBlue, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: VlColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category.desc.isEmpty
                          ? '${category.bundles.length} packs'
                          : category.desc,
                      style: const TextStyle(fontSize: 12, color: VlColors.hint),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: VlColors.hint),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryBundles extends StatelessWidget {
  const _CategoryBundles({
    required this.category,
    required this.onBack,
    required this.onStart,
    this.loadingId,
  });

  final ExamCategory category;
  final VoidCallback onBack;
  final Future<void> Function(ExamBundleInfo) onStart;
  final String? loadingId;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        GestureDetector(
          onTap: onBack,
          child: const Row(
            children: [
              Icon(Icons.arrow_back, size: 16, color: VlColors.accentGreen),
              SizedBox(width: 8),
              Text(
                'Back to categories',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: VlColors.accentGreen,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          category.label,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 16),
        for (final bundle in category.bundles) ...[
          Material(
            color: VlColors.card,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: loadingId != null ? null : () => onStart(bundle),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: VlColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bundle.title,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: VlColors.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${bundle.questionCount} questions · ~${bundle.questionCount} min',
                            style: const TextStyle(
                              fontSize: 11,
                              color: VlColors.hint,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (loadingId == bundle.id)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: VlColors.accentGreen,
                        ),
                      )
                    else
                      const Icon(Icons.play_arrow_rounded,
                          color: VlColors.accentGreen),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _ExamActiveView extends ConsumerWidget {
  const _ExamActiveView({
    required this.formatTime,
    required this.onFinish,
  });

  final String Function(int) formatTime;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final q = app.examQuestions[app.examCurrentIndex];
    final selected = app.examAnswers[app.examCurrentIndex];
    final urgent = app.examTimeLeft <= 60;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                '${app.examCurrentIndex + 1} / ${app.examQuestions.length}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: VlColors.text,
                ),
              ),
              const Spacer(),
              Icon(Icons.timer_outlined,
                  size: 14,
                  color: urgent ? VlColors.accentRed : VlColors.hint),
              const SizedBox(width: 4),
              Text(
                formatTime(app.examTimeLeft),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: urgent ? VlColors.accentRed : VlColors.hint,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              child: ExamQuestionCard(
                question: q,
                selectedIndex: selected,
                disabled: selected != null,
                onSelect: (idx) =>
                    ref.read(appControllerProvider).setExamAnswer(
                          app.examCurrentIndex,
                          idx,
                        ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (app.examCurrentIndex > 0)
                OutlinedButton(
                  onPressed: () => ref
                      .read(appControllerProvider)
                      .setExamIndex(app.examCurrentIndex - 1),
                  child: const Text('Prev'),
                ),
              const Spacer(),
              if (app.examCurrentIndex < app.examQuestions.length - 1)
                FilledButton(
                  onPressed: () => ref
                      .read(appControllerProvider)
                      .setExamIndex(app.examCurrentIndex + 1),
                  style: FilledButton.styleFrom(
                    backgroundColor: VlColors.accentBlue,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Next'),
                )
              else
                FilledButton(
                  onPressed: onFinish,
                  style: FilledButton.styleFrom(
                    backgroundColor: VlColors.accentGreen,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('Submit exam'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExamReviewView extends ConsumerWidget {
  const _ExamReviewView({required this.formatTime});

  final String Function(int) formatTime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final total = app.examQuestions.length;
    final correct = app.examCorrectCount;
    final accuracy = total > 0 ? ((correct / total) * 100).round() : 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: VlColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: VlColors.border),
          ),
          child: Column(
            children: [
              Text(
                '$accuracy%',
                style: const TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  color: VlColors.accentGreen,
                ),
              ),
              const Text(
                'Exam complete',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: VlColors.text,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _MiniStat(label: 'Correct', value: '$correct', color: VlColors.accentGreen),
                  _MiniStat(
                    label: 'Wrong',
                    value: '${total - correct}',
                    color: VlColors.accentRed,
                  ),
                  _MiniStat(
                    label: 'Answered',
                    value: '${app.examAnswers.length}/$total',
                    color: VlColors.text,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () =>
              ref.read(appControllerProvider).closeExamReview(),
          style: FilledButton.styleFrom(
            backgroundColor: VlColors.accentGreen,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Back to Exams'),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: VlColors.hint),
        ),
      ],
    );
  }
}
