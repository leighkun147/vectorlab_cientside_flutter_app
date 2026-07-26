import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/exams_catalog_repository.dart';
import '../../models/question.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../study/widgets/pack_loading_overlay.dart';
import 'widgets/exam_question_card.dart';

final examsCatalogRepositoryProvider = Provider<ExamsCatalogRepository>((ref) {
  return ExamsCatalogRepository();
});

final examsCatalogProvider = FutureProvider.autoDispose<List<ExamCategory>>((
  ref,
) {
  // Always go through versioned loader (handshake → cache / Worker R2 / CDN).
  return ref.watch(examsCatalogRepositoryProvider).load();
});

Future<void> _reloadExamsCatalog(WidgetRef ref, {bool force = true}) async {
  final repo = ref.read(examsCatalogRepositoryProvider);
  if (force) {
    await repo.clearLocalCache();
  } else {
    repo.invalidateMemory();
  }
  // Force a fresh handshake + R2/Worker pull on the next provider read.
  ref.invalidate(examsCatalogProvider);
  await ref.read(examsCatalogProvider.future);
}

String _stripLabelEmoji(String label) {
  final i = label.indexOf(' ');
  if (i <= 0) return label;
  return label.substring(i + 1).trim();
}

class _CatMeta {
  const _CatMeta(this.emoji, this.tint);
  final String emoji;
  final Color tint;
}

_CatMeta _categoryMeta(String key) {
  final k = key.toLowerCase();
  if (k.contains('biology')) return const _CatMeta('🧬', Color(0xFF10B981));
  if (k.contains('chemistry')) return const _CatMeta('🧪', Color(0xFFF59E0B));
  if (k.contains('physics')) return const _CatMeta('⚡', Color(0xFF3B82F6));
  if (k.contains('math')) return const _CatMeta('📐', Color(0xFFA855F7));
  if (k.contains('general')) return const _CatMeta('🧩', Color(0xFFD946EF));
  if (k.contains('history')) return const _CatMeta('📜', Color(0xFFF97316));
  if (k.contains('geography')) return const _CatMeta('🌍', Color(0xFF06B6D4));
  if (k.contains('econ')) return const _CatMeta('📈', Color(0xFF14B8A6));
  if (k.contains('sudden')) return const _CatMeta('💀', Color(0xFFEF4444));
  if (k.contains('boss')) return const _CatMeta('🔥', Color(0xFFF97316));
  if (k.contains('marathon')) return const _CatMeta('🏆', Color(0xFFEAB308));
  return const _CatMeta('📝', Color(0xFFA1A1AA));
}

_CatMeta _bundleMeta(String id) {
  final k = id.toLowerCase();
  if (k.contains('bio')) return const _CatMeta('🧬', Color(0xFF10B981));
  if (k.contains('chem')) return const _CatMeta('🧪', Color(0xFFF59E0B));
  if (k.contains('phys')) return const _CatMeta('⚡', Color(0xFF3B82F6));
  if (k.contains('math')) return const _CatMeta('📐', Color(0xFFA855F7));
  if (k.contains('econ')) return const _CatMeta('📈', Color(0xFF14B8A6));
  if (k.contains('hist')) return const _CatMeta('📜', Color(0xFFF97316));
  if (k.contains('geo')) return const _CatMeta('🌍', Color(0xFF06B6D4));
  if (k.contains('sudden')) return const _CatMeta('💀', Color(0xFFEF4444));
  if (k.contains('boss')) return const _CatMeta('🔥', Color(0xFFF97316));
  if (k.contains('marathon')) return const _CatMeta('🏆', Color(0xFFEAB308));
  return const _CatMeta('📝', Color(0xFFA1A1AA));
}

/// Pixel-close port of TMA `ExamsTab.jsx`.
class ExamsTab extends ConsumerStatefulWidget {
  const ExamsTab({super.key});

  @override
  ConsumerState<ExamsTab> createState() => _ExamsTabState();
}

class _ExamsTabState extends ConsumerState<ExamsTab> {
  ExamCategory? _selectedCategory;
  Timer? _timer;
  String? _loadingId;
  bool _paletteOpen = false;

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
        paletteOpen: _paletteOpen,
        onTogglePalette: () => setState(() => _paletteOpen = !_paletteOpen),
        onFinish: () {
          _timer?.cancel();
          app.finishExam();
        },
        onExit: () {
          _timer?.cancel();
          app.abandonExam();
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
          loading: () => _CatalogLoading(),
          error: (e, _) => _CatalogMessage(
            title: 'Could not load exam catalog.',
            detail: '$e',
            onRetry: () => _reloadExamsCatalog(ref, force: true),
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
            if (categories.isEmpty) {
              return _CatalogMessage(
                title: 'No exam categories published yet.',
                onRetry: () => _reloadExamsCatalog(ref, force: true),
              );
            }
            return _CategoryGrid(
              categories: categories,
              onSelect: (c) => setState(() => _selectedCategory = c),
              onRefresh: () => _reloadExamsCatalog(ref, force: true),
            );
          },
        ),
        if (app.examLoading)
          PackLoadingOverlay(
            label: app.examLoadingLabel,
            examsVariant: true,
          ),
      ],
    );
  }
}

class _CatalogLoading extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: 4,
      itemBuilder: (_, __) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0.04),
              Colors.white.withValues(alpha: 0.08),
              Colors.white.withValues(alpha: 0.04),
            ],
          ),
        ),
      ),
    );
  }
}

class _CatalogMessage extends StatelessWidget {
  const _CatalogMessage({
    required this.title,
    this.detail,
    required this.onRetry,
  });

  final String title;
  final String? detail;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: VlColors.hint),
            ),
            if (detail != null) ...[
              const SizedBox(height: 8),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, color: VlColors.hint),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: VlColors.accentPurple,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Retry',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.categories,
    required this.onSelect,
    required this.onRefresh,
  });

  final List<ExamCategory> categories;
  final ValueChanged<ExamCategory> onSelect;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.assignment_outlined,
                    size: 20, color: VlColors.accentPurple),
                const SizedBox(width: 8),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mock Exam Catalog',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: VlColors.text,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Select an official matriculation past paper or practice bundle',
                        style: TextStyle(fontSize: 12, color: VlColors.hint),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh, color: VlColors.hint, size: 20),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) {
                final cat = categories[i];
                final meta = _categoryMeta(cat.key);
                final n = cat.bundles.length;
                return Material(
                  color: VlColors.card,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: () => onSelect(cat),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: meta.tint.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: meta.tint.withValues(alpha: 0.20),
                              ),
                            ),
                            child: Text(meta.emoji,
                                style: const TextStyle(fontSize: 24)),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _stripLabelEmoji(cat.label),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: VlColors.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            cat.desc,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 9,
                              color: VlColors.hint,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: meta.tint.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: meta.tint.withValues(alpha: 0.20),
                              ),
                            ),
                            child: Text(
                              n == 1 ? '1 Bundle' : '$n Bundles',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: meta.tint,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
              childCount: categories.length,
            ),
          ),
        ),
      ],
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
    final meta = _categoryMeta(category.key);
    final n = category.bundles.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        GestureDetector(
          onTap: onBack,
          child: const Row(
            children: [
              Icon(Icons.arrow_back, size: 16, color: VlColors.accentPurple),
              SizedBox(width: 8),
              Text(
                '← Back to Categories',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: VlColors.accentPurple,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(meta.emoji, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _stripLabelEmoji(category.label),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: VlColors.text,
                ),
              ),
            ),
          ],
        ),
        if (category.desc.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            category.desc,
            style: const TextStyle(fontSize: 12, color: VlColors.hint),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  category.desc.isEmpty ? category.label : category.desc,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: VlColors.text,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: VlColors.accentPurple.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  n == 1 ? '1 Bundle' : '$n Bundles',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: VlColors.accentPurple,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (category.bundles.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: VlColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: const Text(
              'No bundles available in this category yet.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: VlColors.hint),
            ),
          )
        else
          for (final bundle in category.bundles) ...[
            _BundleRow(
              bundle: bundle,
              loading: loadingId == bundle.id,
              dimmed: loadingId != null && loadingId != bundle.id,
              onStart: () => onStart(bundle),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _BundleRow extends StatelessWidget {
  const _BundleRow({
    required this.bundle,
    required this.loading,
    required this.dimmed,
    required this.onStart,
  });

  final ExamBundleInfo bundle;
  final bool loading;
  final bool dimmed;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final meta = _bundleMeta(bundle.id);
    final q = bundle.questionCount;

    return Opacity(
      opacity: dimmed ? 0.45 : 1,
      child: Material(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: (loading || dimmed) ? null : onStart,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: loading
                    ? VlColors.accentPurple.withValues(alpha: 0.40)
                    : Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: meta.tint.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: meta.tint.withValues(alpha: 0.20),
                    ),
                  ),
                  child: loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: VlColors.accentPurple,
                          ),
                        )
                      : Text(meta.emoji, style: const TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bundle.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: VlColors.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (loading)
                        const Text(
                          'Preparing exam…',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: VlColors.accentPurple,
                          ),
                        )
                      else
                        Text.rich(
                          TextSpan(
                            style: const TextStyle(fontSize: 11),
                            children: [
                              TextSpan(
                                text: '$q Qs',
                                style: TextStyle(
                                  color: meta.tint,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              TextSpan(
                                text: '  ·  ',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.20),
                                ),
                              ),
                              TextSpan(
                                text: '$q mins est.',
                                style: const TextStyle(color: VlColors.hint),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: loading
                        ? VlColors.accentPurple.withValues(alpha: 0.20)
                        : Colors.white.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    loading ? 'Loading' : 'Start →',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: loading ? VlColors.accentPurple : VlColors.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExamActiveView extends ConsumerWidget {
  const _ExamActiveView({
    required this.formatTime,
    required this.paletteOpen,
    required this.onTogglePalette,
    required this.onFinish,
    required this.onExit,
  });

  final String Function(int) formatTime;
  final bool paletteOpen;
  final VoidCallback onTogglePalette;
  final VoidCallback onFinish;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final q = app.examQuestions[app.examCurrentIndex];
    final selected = app.examAnswers[app.examCurrentIndex];
    final t = app.examTimeLeft;
    final danger = t < 300;
    final critical = t < 60;

    Color timerBg = Colors.white.withValues(alpha: 0.10);
    Color timerFg = VlColors.text;
    if (critical) {
      timerBg = VlColors.accentRed.withValues(alpha: 0.25);
      timerFg = VlColors.accentRed;
    } else if (danger) {
      timerBg = VlColors.accentOrange.withValues(alpha: 0.20);
      timerFg = VlColors.accentOrange;
    }

    return ColoredBox(
      color: VlColors.background,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: onExit,
                    child: const Row(
                      children: [
                        Icon(Icons.arrow_back,
                            size: 14, color: VlColors.accentRed),
                        SizedBox(width: 4),
                        Text(
                          'Exit',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: VlColors.accentRed,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: timerBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.timer_outlined, size: 16, color: timerFg),
                            const SizedBox(width: 6),
                            Text(
                              formatTime(t),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: timerFg,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: onTogglePalette,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: paletteOpen
                            ? VlColors.accentBlue
                            : Colors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.grid_view_rounded,
                            size: 14,
                            color: paletteOpen ? Colors.white : VlColors.hint,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${app.examCurrentIndex + 1}/${app.examQuestions.length}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color:
                                  paletteOpen ? Colors.white : VlColors.hint,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (paletteOpen)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < app.examQuestions.length; i++)
                          GestureDetector(
                            onTap: () => ref
                                .read(appControllerProvider)
                                .setExamIndex(i),
                            child: Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                color: i == app.examCurrentIndex
                                    ? VlColors.accentBlue
                                    : app.examAnswers.containsKey(i)
                                        ? VlColors.accentGreen
                                            .withValues(alpha: 0.20)
                                        : Colors.white.withValues(alpha: 0.08),
                                border: i == app.examCurrentIndex
                                    ? Border.all(
                                        color: VlColors.accentBlue
                                            .withValues(alpha: 0.50),
                                      )
                                    : null,
                              ),
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: i == app.examCurrentIndex
                                      ? Colors.white
                                      : app.examAnswers.containsKey(i)
                                          ? VlColors.accentGreen
                                          : VlColors.hint,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${app.examAnswers.length} answered',
                      style:
                          const TextStyle(fontSize: 10, color: VlColors.hint),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  if (app.examCurrentIndex > 0)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => ref
                            .read(appControllerProvider)
                            .setExamIndex(app.examCurrentIndex - 1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            '← Prev',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: VlColors.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (app.examCurrentIndex > 0) const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: app.examCurrentIndex <
                              app.examQuestions.length - 1
                          ? () => ref
                              .read(appControllerProvider)
                              .setExamIndex(app.examCurrentIndex + 1)
                          : onFinish,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: app.examCurrentIndex <
                                  app.examQuestions.length - 1
                              ? VlColors.accentBlue
                              : VlColors.accentGreen,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          app.examCurrentIndex < app.examQuestions.length - 1
                              ? 'Next →'
                              : '🏆 Submit Exam',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: app.examCurrentIndex <
                                    app.examQuestions.length - 1
                                ? Colors.white
                                : Colors.black,
                          ),
                        ),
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: VlColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: Column(
            children: [
              const Text(
                'Exam Complete! 📝',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: VlColors.text,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '$accuracy%',
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  color: VlColors.accentGreen,
                ),
              ),
              Text(
                '$correct/$total correct',
                style: const TextStyle(fontSize: 14, color: VlColors.hint),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < app.examQuestions.length; i++) ...[
          Builder(builder: (context) {
            final q = app.examQuestions[i];
            final sel = app.examAnswers[i];
            final ok = sel != null && sel == q.correctAnswerIndex;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: (ok ? VlColors.accentGreen : VlColors.accentRed)
                    .withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: (ok ? VlColors.accentGreen : VlColors.accentRed)
                      .withValues(alpha: 0.20),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        ok ? Icons.check_circle : Icons.cancel,
                        size: 16,
                        color:
                            ok ? VlColors.accentGreen : VlColors.accentRed,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          q.question,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: VlColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (q.explanation.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(left: 24),
                      child: Text(
                        q.explanation,
                        style: const TextStyle(
                          fontSize: 11,
                          color: VlColors.hint,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
        const SizedBox(height: 8),
        GestureDetector(
          onTap: () => ref.read(appControllerProvider).closeExamReview(),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: VlColors.accentGreen,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              '← Back to Exams',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.black,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
