import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/subject_meta.dart';
import '../../models/app_tab.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import 'widgets/chapter_accordion.dart';
import 'widgets/grade_carousel.dart';
import 'widgets/pack_loading_overlay.dart';
import 'widgets/quiz_hud.dart';
import 'widgets/quiz_summary.dart';
import 'widgets/subject_grid.dart';

/// Mirrors TMA `StudyTab.jsx` — subjects → chapters → quiz → summary.
class StudyTab extends ConsumerWidget {
  const StudyTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);

    if (app.quizActive) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: QuizHud(),
      );
    }

    if (app.quizShowSummary) {
      return const QuizSummary();
    }

    if (!app.chaptersReady && app.chaptersError == null) {
      return const Center(
        child: CircularProgressIndicator(color: VlColors.accentGreen),
      );
    }

    if (app.chaptersError != null && app.grades.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Could not load curriculum.\n${app.chaptersError}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: VlColors.hint, fontSize: 13),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    ref.read(appControllerProvider).reloadChapters(),
                style: FilledButton.styleFrom(
                  backgroundColor: VlColors.accentGreen,
                  foregroundColor: Colors.black,
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final showingChapters = app.studyView == StudyViewMode.chapters &&
        app.selectedSubject != null;
    final subjectMeta = app.selectedSubject == null
        ? null
        : SubjectMetaCatalog.of(app.selectedSubject!.key);
    final chapters = app.chaptersForSelectedSubject();

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            if (app.vault.isNotEmpty && !showingChapters)
              _MistakeVaultBanner(
                count: app.vault.length,
                onOpen: () {
                  ref.read(appControllerProvider).setProfileLibraryFocus(true);
                  ref.read(appControllerProvider).setActiveTab(AppTab.profile);
                },
              ),
            if (showingChapters) ...[
              GestureDetector(
                onTap: () =>
                    ref.read(appControllerProvider).backToSubjects(),
                child: const Row(
                  children: [
                    Icon(Icons.arrow_back, size: 16, color: VlColors.accentGreen),
                    SizedBox(width: 8),
                    Text(
                      'Back to subjects',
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
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: (subjectMeta?.accent ?? VlColors.hint)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (subjectMeta?.accent ?? VlColors.hint)
                            .withValues(alpha: 0.22),
                      ),
                    ),
                    child: Icon(
                      subjectMeta?.icon ?? Icons.bookmark_outline,
                      size: 20,
                      color: subjectMeta?.accent ?? VlColors.hint,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          subjectMeta?.label ?? 'Subject',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: VlColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Grade ${app.selectedGrade} · ${chapters.length} units',
                          style: const TextStyle(
                            fontSize: 11,
                            color: VlColors.hint,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ChapterAccordion(
                units: chapters,
                loadingTopic: app.loadingTopic,
                onPracticeTopic: (chapter, sub) {
                  ref.read(appControllerProvider).startSprint(
                        chapter: chapter,
                        subchapter: sub,
                      );
                },
              ),
            ] else ...[
              if (app.grades.isNotEmpty)
                GradeCarousel(
                  grades: app.grades,
                  selected: app.selectedGrade,
                  onSelect: (g) =>
                      ref.read(appControllerProvider).setSelectedGrade(g),
                ),
              const SizedBox(height: 16),
              if (app.subjectsForSelectedGrade().isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Text(
                    app.chaptersReady
                        ? 'No subjects published for Grade ${app.selectedGrade} in curriculum v${ref.read(chaptersRepositoryProvider).version ?? '?'}'
                        : 'No subjects available for Grade ${app.selectedGrade}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: VlColors.hint, fontSize: 14),
                  ),
                )
              else ...[
                SubjectGrid(
                  subjects: app.subjectsForSelectedGrade(),
                  onSelect: (s) =>
                      ref.read(appControllerProvider).openSubject(s),
                ),
                const SizedBox(height: 12),
                Text(
                  'Curriculum from Worker/R2 · v${ref.watch(chaptersRepositoryProvider).version ?? '—'}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    color: VlColors.hint.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ],
          ],
        ),
        if (app.sprintLoading)
          PackLoadingOverlay(label: app.loadingLabel),
      ],
    );
  }
}

class _MistakeVaultBanner extends StatelessWidget {
  const _MistakeVaultBanner({required this.count, required this.onOpen});

  final int count;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VlColors.accentRed.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: VlColors.accentRed.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Mistake Vault · $count',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: VlColors.text,
              ),
            ),
          ),
          Material(
            color: VlColors.accentRed,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(8),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text(
                  'Open library',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
