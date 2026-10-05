import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/subject_meta.dart';
import '../../models/app_tab.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../profile/study_plan_view.dart';
import 'widgets/chapter_grid.dart';
import 'widgets/chapter_roadmap.dart';
import 'widgets/grade_carousel.dart';
import 'widgets/learn_card_viewer.dart';
import 'widgets/pack_loading_overlay.dart';
import 'widgets/quiz_hud.dart';
import 'widgets/quiz_summary.dart';
import 'widgets/subject_grid.dart';
import 'widgets/topic_action_sheet.dart';
import 'widgets/roadmap_node.dart'; // For BouncingPressable

/// Mirrors TMA `StudyTab.jsx` — subjects → chapters → roadmap → learn/practice with smooth transitions.
class StudyTab extends ConsumerWidget {
  const StudyTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);

    if (app.learnSession != null) {
      return LearnCardViewer(
        session: app.learnSession!,
        onClose: () => ref.read(appControllerProvider).closeLearnSession(),
        onCompleted: () {
          final s = app.learnSession;
          if (s == null) return;
          final ctrl = ref.read(appControllerProvider);
          ctrl.markTopicLearned(
            chapter: s.chapter,
            topic: s.topic,
          );
          ctrl.advanceStudyPlanCursor();
          if (!s.fromPlan) return;
          ctrl.showToast('Topic learned! Starting practice...');
          final chapter = s.chapter;
          final topic = s.topic;
          final hub = s.hubFolder;
          final nested = s.nested;
          ctrl.closeLearnSession();
          ctrl.startSprint(
            chapter: chapter,
            subchapter: topic,
            hubFolder: hub,
            nested: nested,
          );
        },
        onAwardXp: (xp) {
          ref.read(appControllerProvider).awardLearnXp(xp);
        },
      );
    }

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
    final showingRoadmap = app.studyView == StudyViewMode.roadmap &&
        app.selectedChapter != null &&
        app.selectedSubject != null;
    final chapters = app.chaptersForSelectedSubject();

    final Widget body;
    if (showingRoadmap) {
      body = _buildRoadmapView(context, ref, app);
    } else if (showingChapters) {
      body = _buildChaptersView(context, ref, app, chapters);
    } else {
      body = _buildSubjectsView(context, ref, app);
    }

    return Stack(
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: body,
        ),
        if (app.sprintLoading)
          PackLoadingOverlay(label: app.loadingLabel),
        if (app.sheetTopic != null)
          TopicActionSheet(
            topic: app.sheetTopic!.topic,
            chapter: app.sheetTopic!.chapter,
            busy: app.sprintLoading,
            learnAllowed: app.sheetTopic!.state == 'current' ||
                app.sheetTopic!.state == 'completed' ||
                app.sheetTopic!.state.isEmpty,
            onClose: () =>
                ref.read(appControllerProvider).clearSheetTopic(),
            onPractice: () {
              final t = app.sheetTopic!;
              ref.read(appControllerProvider).startSprint(
                    chapter: t.chapter,
                    subchapter: t.topic,
                    hubFolder: t.hubFolder,
                    nested: t.nested || t.kind == 'parent',
                  );
            },
            onLearn: () {
              final t = app.sheetTopic!;
              ref.read(appControllerProvider).startLearn(
                    chapter: t.chapter,
                    topic: t.topic,
                    hubFolder: t.hubFolder,
                    nested: t.nested || t.kind == 'parent',
                  );
            },
          ),
      ],
    );
  }

  Widget _buildSubjectsView(BuildContext context, WidgetRef ref, AppController app) {
    return ListView(
      key: const ValueKey('subjects_view'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        const StudyPlanContinueCard(),
        if (app.vault.isNotEmpty)
          _MistakeVaultBanner(
            count: app.vault.length,
            onOpen: () {
              ref.read(appControllerProvider).setProfileLibraryFocus(true);
              ref.read(appControllerProvider).setActiveTab(AppTab.profile);
            },
          ),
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
              'No subjects for Grade ${app.selectedGrade} yet',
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
        ],
      ],
    );
  }

  Widget _buildChaptersView(
    BuildContext context,
    WidgetRef ref,
    AppController app,
    List<ChapterUnit> chapters,
  ) {
    final subjectMeta = SubjectMetaCatalog.of(app.selectedSubject!.key);
    return ListView(
      key: const ValueKey('chapters_view'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        BouncingPressable(
          onTap: () => ref.read(appControllerProvider).backToSubjects(),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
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
                color: (subjectMeta.accent)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: (subjectMeta.accent)
                      .withValues(alpha: 0.22),
                ),
              ),
              child: Icon(
                subjectMeta.icon,
                size: 20,
                color: subjectMeta.accent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subjectMeta.label,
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
        ChapterGrid(
          chapters: chapters,
          accent: subjectMeta.accent,
          completedByChapter: app.completedByChapterForSubject(),
          onSelect: (chapter) =>
              ref.read(appControllerProvider).openChapterRoadmap(chapter),
        ),
      ],
    );
  }

  Widget _buildRoadmapView(BuildContext context, WidgetRef ref, AppController app) {
    final subjectMeta = SubjectMetaCatalog.of(app.selectedSubject!.key);
    return ListView(
      key: const ValueKey('roadmap_view'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        BouncingPressable(
          onTap: () => ref.read(appControllerProvider).backToChapters(),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back, size: 16, color: VlColors.accentGreen),
              SizedBox(width: 8),
              Text(
                'Back to chapters',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: VlColors.accentGreen,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          app.selectedChapter!.title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${subjectMeta.label} · Grade ${app.selectedGrade}',
          style: const TextStyle(fontSize: 11, color: VlColors.hint),
        ),
        const SizedBox(height: 12),
        ChapterRoadMap(
          chapter: app.selectedChapter!,
          subjectKey: app.selectedSubject!.key,
          completedLabels: app.completedLabelsForChapter(
            app.selectedChapter!.title,
          ),
          onSelectTopic: (topic) =>
              ref.read(appControllerProvider).setSheetTopic(topic),
        ),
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
          BouncingPressable(
            onTap: onOpen,
            child: Material(
              color: VlColors.accentRed,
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
