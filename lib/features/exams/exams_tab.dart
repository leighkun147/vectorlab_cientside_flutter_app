import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/exam_timing.dart';
import '../../data/exams_catalog_repository.dart';
import '../../data/question_pack_service.dart';
import '../../models/app_tab.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../study/widgets/pack_loading_overlay.dart';
import '../study/widgets/practice_question.dart';
import '../study/widgets/roadmap_node.dart'; // For BouncingPressable
import 'widgets/exam_question_card.dart';
import 'widgets/exam_review_pager.dart';

final examsCatalogRepositoryProvider = Provider<ExamsCatalogRepository>((ref) {
  return examsCatalogRepository;
});

/// Keep-alive so leaving Exams does not flash a skeleton.
final examsCatalogProvider = FutureProvider<List<ExamGrade>>((ref) async {
  final repo = ref.watch(examsCatalogRepositoryProvider);
  final authed = ref.watch(
    appControllerProvider.select((app) => app.isAuthenticated),
  );
  final stream = ref.watch(
    appControllerProvider.select((app) => app.userProfile.studyStream),
  );
  final grade = ref.watch(
    appControllerProvider.select((app) => app.userProfile.grade),
  );
  await repo.load();
  if (!authed) return repo.gradesForStream('default');
  return repo.gradesForStream(stream, profileGrade: grade);
});

Future<void> _reloadExamsCatalog(WidgetRef ref, {bool force = true}) async {
  final repo = ref.read(examsCatalogRepositoryProvider);
  if (force) {
    await repo.clearLocalCache();
  } else {
    repo.invalidateMemory();
  }
  ref.invalidate(examsCatalogProvider);
  await ref.read(examsCatalogProvider.future);
}

_CatMeta _subjectMeta(String key) {
  final k = key.toLowerCase();
  if (k.contains('biology')) return const _CatMeta('🧬', Color(0xFF10B981));
  if (k.contains('chemistry')) return const _CatMeta('🧪', Color(0xFFF59E0B));
  if (k.contains('physics')) return const _CatMeta('⚡', Color(0xFF3B82F6));
  if (k.contains('math')) return const _CatMeta('📐', Color(0xFFA855F7));
  if (k.contains('history')) return const _CatMeta('📜', Color(0xFFF97316));
  if (k.contains('geography')) return const _CatMeta('🌍', Color(0xFF06B6D4));
  if (k.contains('econ')) return const _CatMeta('📈', Color(0xFF14B8A6));
  if (k.contains('english')) return const _CatMeta('📚', Color(0xFF38BDF8));
  return const _CatMeta('📝', Color(0xFFA1A1AA));
}

class _CatMeta {
  const _CatMeta(this.emoji, this.tint);
  final String emoji;
  final Color tint;
}

/// Pixel-close port of TMA `ExamsTab.jsx` (v2 grade → section → subject → bundles).
class ExamsTab extends ConsumerStatefulWidget {
  const ExamsTab({super.key});

  @override
  ConsumerState<ExamsTab> createState() => _ExamsTabState();
}

class _ExamsTabState extends ConsumerState<ExamsTab> {
  int? _selectedGradeNum;
  String? _sectionKey;
  String? _yearKey;
  String? _subjectKey;
  Timer? _timer;
  String? _loadingId;
  bool _paletteOpen = false;
  ExamSubject? _pastYearPending;
  String _pastYearLabel = '';

  AppController? _app;

  @override
  void initState() {
    super.initState();
    _app = ref.read(appControllerProvider);
    _app!.pushBackHandler(_onAndroidBack);
  }

  @override
  void dispose() {
    _app?.removeBackHandler(_onAndroidBack);
    _app = null;
    _timer?.cancel();
    super.dispose();
  }

  bool _onAndroidBack() {
    final app = ref.read(appControllerProvider);
    if (app.activeTab != AppTab.exams) return false;
    if (app.examActive || app.examShowReview) return false;
    if (_subjectKey != null) {
      setState(() => _subjectKey = null);
      return true;
    }
    if (_yearKey != null) {
      setState(() => _yearKey = null);
      return true;
    }
    if (_sectionKey != null && _needsSectionPick()) {
      setState(() => _sectionKey = null);
      return true;
    }
    return false;
  }

  bool _needsSectionPick([ExamGrade? grade]) {
    final g = grade ?? _currentGrade(ref.read(examsCatalogProvider).valueOrNull);
    final visible = examSectionsForGrade(g);
    return visible.isNotEmpty;
  }

  ExamGrade? _currentGrade(List<ExamGrade>? grades) {
    if (grades == null || grades.isEmpty) return null;
    if (_selectedGradeNum != null) {
      return grades.cast<ExamGrade?>().firstWhere(
            (g) => g!.gradeNum == _selectedGradeNum,
            orElse: () => grades.first,
          );
    }
    return grades.first;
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
    final app = ref.read(appControllerProvider);
    if (!app.isAuthenticated) {
      await app.requestSignIn();
      return;
    }
    setState(() => _loadingId = bundle.id);
    app.setExamLoading(loading: true, label: bundle.displayTitle);

    try {
      final packs = ref.read(questionPackServiceProvider);
      packs.syncAuth(app.authToken);
      final questions = await packs.loadExamBundle(
        bundle.id,
        folder: bundle.folder,
        filename: bundle.filename,
      );
      if (questions.isEmpty) {
        app.showToast('Exam pack not found. Try another exam.',
            type: ToastType.error);
        return;
      }
      unawaited(app.refreshCreditsIntoStore());
      final subjectLabel = subjectFromExamFolder(bundle.folder);
      final seconds = computeExamTimeLimitSeconds(
        subjectLabel.isNotEmpty ? subjectLabel : bundle.displayTitle,
        questions.length,
      );
      app.startExam(
        subjectLabel.isNotEmpty ? subjectLabel : bundle.id,
        questions,
        seconds,
      );
      _startTimer();
      app.showToast('Loaded ${questions.length} questions');
    } on PackLoadException catch (e) {
      app.showToast(
        e.message.isNotEmpty ? e.message : 'Could not load exam bundle.',
        type: ToastType.error,
      );
    } catch (e) {
      app.showToast('Could not load exam bundle. Check connection.',
          type: ToastType.error);
      debugPrint('[VL] exam start failed: $e');
    } finally {
      if (mounted) setState(() => _loadingId = null);
      app.setExamLoading(loading: false);
    }
  }

  String _formatTime(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  void _ensureGradeSelection(List<ExamGrade> grades) {
    if (grades.isEmpty || _selectedGradeNum != null) return;
    final profile = ref.read(appControllerProvider).userProfile.grade;
    final match = grades.where((g) => g.gradeNum == profile).toList();
    final pick = match.isNotEmpty ? match.first : grades.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selectedGradeNum != null) return;
      setState(() {
        _selectedGradeNum = pick.gradeNum;
        final visible = examSectionsForGrade(pick);
        _sectionKey = visible.isNotEmpty ? visible.first.key : pick.sections.firstOrNull?.key;
        _yearKey = null;
        _subjectKey = null;
      });
    });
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
      return ExamReviewPager(
        questions: app.examQuestions,
        answers: app.examAnswers,
        onClose: () => ref.read(appControllerProvider).closeExamReview(),
      );
    }

    final catalog = ref.watch(examsCatalogProvider);
    final warm = examsCatalogRepository.memoryCache;

    return Stack(
      children: [
        catalog.when(
          loading: () {
            if (warm != null) return _buildCatalogBody(warm);
            return const _CatalogLoading();
          },
          error: (e, _) {
            if (warm != null) return _buildCatalogBody(warm);
            return _CatalogMessage(
              title: 'Could not load exam catalog.',
              detail: '$e',
              onRetry: () => _reloadExamsCatalog(ref, force: true),
            );
          },
          data: (grades) => _buildCatalogBody(grades),
        ),
        if (app.examLoading)
          PackLoadingOverlay(
            label: app.examLoadingLabel,
            examsVariant: true,
          ),
        if (_pastYearPending != null)
          _PastYearModeSheet(
            subject: _pastYearPending!,
            yearLabel: _pastYearLabel,
            busy: _loadingId != null,
            onClose: () => setState(() => _pastYearPending = null),
            onPractice: () => _startPastYear(_pastYearPending!, 'practice'),
            onMock: () => _startPastYear(_pastYearPending!, 'mock'),
          ),
      ],
    );
  }

  Widget _buildCatalogBody(List<ExamGrade> rawGrades) {
    final grades = sortExamGradesForProfile(rawGrades, null);
    _ensureGradeSelection(grades);
    if (grades.isEmpty) {
      return _CatalogMessage(
        title: 'Exam catalog is empty. Publish model_exams_structure.json.',
        onRetry: () => _reloadExamsCatalog(ref, force: true),
      );
    }

    final current = _currentGrade(grades)!;
    final visibleSections = examSectionsForGrade(current);
    final needsSectionPick = visibleSections.isNotEmpty;
    final currentSection = () {
      if (needsSectionPick) {
        return current.sections.cast<ExamSection?>().firstWhere(
              (s) => s!.key == _sectionKey,
              orElse: () => visibleSections.first,
            )!;
      }
      return current.sections.first;
    }();

    final Widget body;

    if (_subjectKey != null) {
      final subject = _findSubject(currentSection, _subjectKey!);
      if (subject != null) {
        body = _SubjectBundlesView(
          key: ValueKey('bundles_${_subjectKey}'),
          subject: subject,
          gradeLabel: current.label,
          onBack: () => setState(() => _subjectKey = null),
          loadingId: _loadingId,
          onStart: _startBundle,
        );
      } else {
        body = const SizedBox.shrink();
      }
    } else if (currentSection.isYearFirst && _yearKey != null) {
      final year = currentSection.years.cast<ExamPastYear?>().firstWhere(
            (y) => y!.key == _yearKey,
            orElse: () => null,
          );
      if (year != null) {
        body = _SubjectGridView(
          key: ValueKey('grid_${_yearKey}'),
          title: year.label,
          subtitle: 'ልምምድ ወይም የጊዜ ገደብ ያለው ሞክ ፈተና ይምረጡ',
          subjects: year.subjects,
          pastYear: true,
          onBack: () => setState(() => _yearKey = null),
          onSelect: (s) => setState(() {
            _pastYearPending = s;
            _pastYearLabel = year.label;
          }),
        );
      } else {
        body = const SizedBox.shrink();
      }
    } else {
      body = ListView(
        key: const ValueKey('catalog_main_list'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Row(
            children: [
              const Icon(Icons.assignment_outlined,
                  size: 20, color: VlColors.accentPurple),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'የሙከራ ፈተና ካታሎግ',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: VlColors.text,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _reloadExamsCatalog(ref, force: true),
                icon: const Icon(Icons.refresh, color: VlColors.hint, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'ኦፊሴላዊ የማትሪኩሌሽን ልምምድ ፈተና ይምረጡ',
            style: TextStyle(fontSize: 12, color: VlColors.hint),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: grades.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final g = grades[i];
                final selected = g.gradeNum == _selectedGradeNum;
                return ChoiceChip(
                  label: Text(g.label),
                  selected: selected,
                  onSelected: (_) {
                    setState(() {
                      _selectedGradeNum = g.gradeNum;
                      final vis = examSectionsForGrade(g);
                      _sectionKey =
                          vis.isNotEmpty ? vis.first.key : g.sections.firstOrNull?.key;
                      _yearKey = null;
                      _subjectKey = null;
                    });
                  },
                  selectedColor: VlColors.accentPurple.withValues(alpha: 0.25),
                  labelStyle: TextStyle(
                    color: selected ? VlColors.accentPurple : VlColors.text,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  backgroundColor: VlColors.card,
                  side: BorderSide(
                    color: selected
                        ? VlColors.accentPurple.withValues(alpha: 0.5)
                        : Colors.white.withValues(alpha: 0.08),
                  ),
                );
              },
            ),
          ),
          if (needsSectionPick) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: visibleSections.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final s = visibleSections[i];
                  final selected = s.key == currentSection.key;
                  return ChoiceChip(
                    label: Text(s.label),
                    selected: selected,
                    onSelected: (_) {
                      setState(() {
                        _sectionKey = s.key;
                        _yearKey = null;
                        _subjectKey = null;
                      });
                    },
                    selectedColor: VlColors.accentBlue.withValues(alpha: 0.25),
                    labelStyle: TextStyle(
                      color: selected ? VlColors.accentBlue : VlColors.text,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                    backgroundColor: VlColors.card,
                    side: BorderSide(
                      color: selected
                          ? VlColors.accentBlue.withValues(alpha: 0.5)
                          : Colors.white.withValues(alpha: 0.08),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (currentSection.isYearFirst)
            ..._yearCards(currentSection)
          else
            ..._subjectCards(currentSection.subjects),
        ],
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: body,
    );
  }

  List<Widget> _yearCards(ExamSection section) {
    if (section.years.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Text(
            'No past-year exams for this stream.',
            textAlign: TextAlign.center,
            style: TextStyle(color: VlColors.hint),
          ),
        ),
      ];
    }
    return [
      _CatalogTileGrid(
        children: [
          for (final year in section.years)
            _CatalogTile(
              title: year.label,
              subtitle: '${year.subjects.length} exams',
              emoji: '📅',
              tint: VlColors.accentOrange,
              onTap: () => setState(() {
                _yearKey = year.key;
                _subjectKey = null;
              }),
            ),
        ],
      ),
    ];
  }

  List<Widget> _subjectCards(List<ExamSubject> subjects) {
    if (subjects.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Text(
            'No subjects in this section.',
            textAlign: TextAlign.center,
            style: TextStyle(color: VlColors.hint),
          ),
        ),
      ];
    }
    return [
      _CatalogTileGrid(
        children: [
          for (final subject in subjects)
            Builder(builder: (context) {
              final meta = _subjectMeta(subject.key);
              final qCount = subject.bundles.isNotEmpty
                  ? subject.bundles.first.questionCount
                  : 0;
              final duration = qCount > 0
                  ? formatExamDuration(subject.label, qCount)
                  : null;
              return _CatalogTile(
                title: subject.label,
                subtitle: [
                  if (qCount > 0) '$qCount Qs',
                  if (duration != null && duration.isNotEmpty) duration,
                  if (qCount == 0)
                    '${subject.bundles.length} exam${subject.bundles.length == 1 ? '' : 's'}',
                ].where((s) => s.isNotEmpty).join(' · '),
                emoji: meta.emoji,
                tint: meta.tint,
                onTap: () => setState(() => _subjectKey = subject.key),
              );
            }),
        ],
      ),
    ];
  }

  Future<void> _startPastYear(ExamSubject subject, String mode) async {
    final bundle = subject.bundles.isNotEmpty ? subject.bundles.first : null;
    if (bundle == null || _loadingId != null) return;
    final app = ref.read(appControllerProvider);
    if (!app.isAuthenticated) {
      await app.requestSignIn();
      return;
    }
    setState(() {
      _pastYearPending = null;
      _loadingId = bundle.id;
    });
    final label = mode == 'practice'
        ? '${subject.label} · Practice'
        : (bundle.displayTitle.isNotEmpty ? bundle.displayTitle : subject.label);
    app.setExamLoading(loading: true, label: label);
    try {
      final packs = ref.read(questionPackServiceProvider);
      packs.syncAuth(app.authToken);
      final questions = await packs.loadPastYearExam(
        r2Prefix: subject.folder,
        filename: bundle.filename.isNotEmpty ? bundle.filename : bundle.id,
        title: subject.label,
      );
      if (questions.isEmpty) {
        app.showToast('Exam pack not found. Try another exam.',
            type: ToastType.error);
        return;
      }
      unawaited(app.refreshCreditsIntoStore());
      final seconds = mode == 'practice'
          ? (questions.length * 180).clamp(3600, 7200)
          : computeExamTimeLimitSeconds(subject.label, questions.length);
      app.startExam(subject.label, questions, seconds, mode: mode);
      _startTimer();
      app.showToast('Loaded ${questions.length} questions');
    } on PackLoadException catch (e) {
      app.showToast(
        e.message.isNotEmpty ? e.message : 'Could not load exam bundle.',
        type: ToastType.error,
      );
    } catch (e) {
      app.showToast('Could not load exam bundle. Check connection.',
          type: ToastType.error);
      debugPrint('[VL] past year start failed: $e');
    } finally {
      if (mounted) setState(() => _loadingId = null);
      app.setExamLoading(loading: false);
    }
  }

  ExamSubject? _findSubject(ExamSection section, String key) {
    if (section.isYearFirst) {
      for (final year in section.years) {
        for (final s in year.subjects) {
          if (s.key == key) return s;
        }
      }
      return null;
    }
    return section.subjects.cast<ExamSubject?>().firstWhere(
          (s) => s!.key == key,
          orElse: () => null,
        );
  }
}

class _CatalogTileGrid extends StatelessWidget {
  const _CatalogTileGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.92,
      children: children,
    );
  }
}

class _CatalogTile extends StatelessWidget {
  const _CatalogTile({
    required this.title,
    required this.subtitle,
    required this.emoji,
    required this.tint,
    required this.onTap,
    this.badge,
  });

  final String title;
  final String subtitle;
  final String emoji;
  final Color tint;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VlColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: tint.withValues(alpha: 0.22)),
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 18)),
                  ),
                  if (badge != null) ...[
                    const Spacer(),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: VlColors.accentPurple.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badge!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: VlColors.accentPurple,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: VlColors.text,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: VlColors.hint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubjectGridView extends StatelessWidget {
  const _SubjectGridView({
    super.key,
    required this.title,
    required this.subtitle,
    required this.subjects,
    required this.onBack,
    required this.onSelect,
    this.pastYear = false,
  });

  final String title;
  final String subtitle;
  final List<ExamSubject> subjects;
  final VoidCallback onBack;
  final ValueChanged<ExamSubject> onSelect;
  final bool pastYear;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        BouncingPressable(
          onTap: onBack,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back, size: 16, color: VlColors.accentPurple),
              SizedBox(width: 8),
              Text(
                'ተመለስ',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: VlColors.accentPurple,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: VlColors.text,
          ),
        ),
        Text(subtitle,
            style: const TextStyle(fontSize: 12, color: VlColors.hint)),
        const SizedBox(height: 16),
        _CatalogTileGrid(
          children: [
            for (final subject in subjects)
              Builder(builder: (context) {
                final meta = _subjectMeta(subject.key);
                final qCount = subject.bundles.isNotEmpty
                    ? subject.bundles.first.questionCount
                    : 0;
                final duration = qCount > 0
                    ? formatExamDuration(subject.label, qCount)
                    : null;
                return _CatalogTile(
                  title: subject.label,
                  subtitle: [
                    if (qCount > 0) '$qCount questions',
                    if (duration != null && duration.isNotEmpty) duration,
                  ].where((s) => s.isNotEmpty).join(' · '),
                  emoji: meta.emoji,
                  tint: meta.tint,
                  badge: pastYear ? 'Past year' : null,
                  onTap: () => onSelect(subject),
                );
              }),
          ],
        ),
      ],
    );
  }
}

class _PastYearModeSheet extends StatelessWidget {
  const _PastYearModeSheet({
    required this.subject,
    required this.yearLabel,
    required this.busy,
    required this.onClose,
    required this.onPractice,
    required this.onMock,
  });

  final ExamSubject subject;
  final String yearLabel;
  final bool busy;
  final VoidCallback onClose;
  final VoidCallback onPractice;
  final VoidCallback onMock;

  @override
  Widget build(BuildContext context) {
    final meta = _subjectMeta(subject.key);
    final qCount =
        subject.bundles.isNotEmpty ? subject.bundles.first.questionCount : 0;
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          decoration: const BoxDecoration(
            color: VlColors.card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            border: Border(top: BorderSide(color: Colors.white24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: meta.tint.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border:
                          Border.all(color: meta.tint.withValues(alpha: 0.25)),
                    ),
                    child: Text(meta.emoji, style: const TextStyle(fontSize: 18)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          yearLabel.isNotEmpty ? yearLabel : 'Past year exam',
                          style: const TextStyle(
                            fontSize: 11,
                            color: VlColors.hint,
                          ),
                        ),
                        Text(
                          subject.label,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: VlColors.text,
                          ),
                        ),
                        Text(
                          qCount > 0
                              ? '$qCount questions · choose a mode'
                              : 'Choose a mode',
                          style: const TextStyle(
                            fontSize: 11,
                            color: VlColors.hint,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: onClose,
                    icon: const Icon(Icons.close, color: VlColors.hint),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _ModeChoice(
                      icon: Icons.menu_book_outlined,
                      title: 'Practice',
                      subtitle: 'Right / wrong + explain',
                      accent: VlColors.accentGreen,
                      enabled: !busy,
                      onTap: onPractice,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ModeChoice(
                      icon: Icons.school_outlined,
                      title: 'Mock exam',
                      subtitle: 'Timed · feedback at end',
                      accent: VlColors.accentPurple,
                      enabled: !busy,
                      onTap: onMock,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeChoice extends StatelessWidget {
  const _ModeChoice({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accent.withValues(alpha: 0.4)),
            ),
            child: Column(
              children: [
                Icon(icon, color: accent, size: 24),
                const SizedBox(height: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: accent.withValues(alpha: 0.85),
                    height: 1.3,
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

class _SubjectBundlesView extends StatelessWidget {
  const _SubjectBundlesView({
    super.key,
    required this.subject,
    required this.gradeLabel,
    required this.onBack,
    required this.onStart,
    this.loadingId,
  });

  final ExamSubject subject;
  final String gradeLabel;
  final VoidCallback onBack;
  final Future<void> Function(ExamBundleInfo) onStart;
  final String? loadingId;

  @override
  Widget build(BuildContext context) {
    final meta = _subjectMeta(subject.key);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        BouncingPressable(
          onTap: onBack,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back, size: 16, color: VlColors.accentPurple),
              SizedBox(width: 8),
              Text(
                'Back to subjects',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: VlColors.accentPurple,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text(meta.emoji, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                subject.label,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: VlColors.text,
                ),
              ),
            ),
          ],
        ),
        Text(
          '$gradeLabel · ${subject.bundles.length} sets',
          style: const TextStyle(fontSize: 12, color: VlColors.hint),
        ),
        const SizedBox(height: 16),
        for (final group in subject.bundleGroups) ...[
          Text(
            group.label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: VlColors.hint,
            ),
          ),
          const SizedBox(height: 8),
          for (final bundle in group.bundles) ...[
            _BundleRow(
              bundle: bundle,
              tint: meta.tint,
              emoji: meta.emoji,
              loading: loadingId == bundle.id,
              dimmed: loadingId != null && loadingId != bundle.id,
              onStart: () => onStart(bundle),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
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
    required this.tint,
    required this.emoji,
  });

  final ExamBundleInfo bundle;
  final bool loading;
  final bool dimmed;
  final VoidCallback onStart;
  final Color tint;
  final String emoji;

  @override
  Widget build(BuildContext context) {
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
                    color: tint.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tint.withValues(alpha: 0.20)),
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
                      : Text(emoji, style: const TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bundle.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: VlColors.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        loading
                            ? 'Preparing exam…'
                            : '$q Qs  ·  $q mins est.',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: loading ? VlColors.accentPurple : tint,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 0,
                  child: Text(
                    loading ? 'Loading' : 'Start →',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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

class _CatalogLoading extends StatelessWidget {
  const _CatalogLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(color: VlColors.accentPurple),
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
              ),
              child: const Text('Retry'),
            ),
          ],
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
                  Flexible(
                    child: GestureDetector(
                    onTap: onTogglePalette,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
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
                          Flexible(
                            child: Text(
                            '${app.examCurrentIndex + 1}/${app.examQuestions.length}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color:
                                  paletteOpen ? Colors.white : VlColors.hint,
                            ),
                          ),
                          ),
                        ],
                      ),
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
                child: app.isExamPractice
                    ? PracticeQuestion(
                        question: q,
                        selectedIndex: selected,
                        isLocked: selected != null,
                        showExplanation: true,
                        onSelect: (idx) =>
                            ref.read(appControllerProvider).setExamAnswer(
                                  app.examCurrentIndex,
                                  idx,
                                ),
                      )
                    : ExamQuestionCard(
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
                              : (app.isExamPractice
                                  ? 'Finish practice'
                                  : '🏆 ፈተና አስገባ'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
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
