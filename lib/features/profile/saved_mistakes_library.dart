import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/subject_meta.dart';
import '../../models/app_tab.dart';
import '../../models/question.dart';
import '../../state/app_controller.dart';

/// Port of TMA `SavedMistakesLibrary.jsx`.
class SavedMistakesLibrary extends ConsumerStatefulWidget {
  const SavedMistakesLibrary({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<SavedMistakesLibrary> createState() =>
      _SavedMistakesLibraryState();
}

class _SavedMistakesLibraryState extends ConsumerState<SavedMistakesLibrary> {
  late String _section;

  @override
  void initState() {
    super.initState();
    final vault = ref.read(appControllerProvider).vault;
    _section = vault.isNotEmpty ? 'mistakes' : 'saved';
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    final vault = app.vault;
    final saved = app.savedQuestions;
    final isPro = app.userProfile.tierLevel.toLowerCase() == 'pro';
    final list = _section == 'saved' ? saved : vault;
    final grouped = _groupByCurriculum(list);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        GestureDetector(
          onTap: widget.onBack,
          child: const Row(
            children: [
              Icon(Icons.arrow_back, size: 16, color: VlColors.accentGreen),
              SizedBox(width: 8),
              Text(
                'Back to Profile',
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
        const Text(
          'Saved & Mistakes',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Stored on this device only · Saved ${saved.length}/50 · Mistakes ${vault.length}/50',
          style: const TextStyle(fontSize: 11, color: VlColors.hint),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Row(
            children: [
              _SegTab(
                label: 'Mistakes (${vault.length})',
                icon: Icons.error_outline,
                selected: _section == 'mistakes',
                onTap: () => setState(() => _section = 'mistakes'),
              ),
              _SegTab(
                label: 'Saved (${saved.length})',
                icon: Icons.bookmark_outline,
                selected: _section == 'saved',
                onTap: () => setState(() => _section = 'saved'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_section == 'mistakes' && vault.isNotEmpty)
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    final questions = [...vault]..shuffle();
                    app.startQuiz('vault', questions, QuizType.vault);
                    app.setActiveTab(AppTab.study);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: VlColors.accentRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Review all mistakes',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () {
                  app.clearVault();
                  app.showToast('Mistakes cleared');
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: VlColors.accentRed,
                  side: BorderSide(
                    color: VlColors.accentRed.withValues(alpha: 0.25),
                  ),
                  backgroundColor:
                      VlColors.accentRed.withValues(alpha: 0.10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Clear',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        if (_section == 'saved') ...[
          if (!isPro)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: VlColors.accentOrange.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: VlColors.accentOrange.withValues(alpha: 0.25),
                ),
              ),
              child: const Text(
                'Saving questions is a Pro feature. Upgrade to bookmark up to 50 questions.',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: VlColors.accentOrange,
                ),
              ),
            )
          else if (saved.isNotEmpty)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () {
                  app.clearSavedQuestions();
                  app.showToast('Saved list cleared');
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: VlColors.hint,
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                  backgroundColor: Colors.white.withValues(alpha: 0.05),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Clear all saved',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
        const SizedBox(height: 12),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
            child: Column(
              children: [
                Text(
                  _section == 'saved'
                      ? 'No saved questions yet'
                      : 'No mistakes stored',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: VlColors.text,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _section == 'saved'
                      ? (isPro
                          ? 'Tap Save on a practice question to keep it here.'
                          : 'Pro students can save questions during practice.')
                      : 'Wrong answers from study practice appear here automatically (last 50).',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: VlColors.hint),
                ),
              ],
            ),
          )
        else
          for (final gradeGroup in grouped) ...[
            Text(
              'GRADE ${gradeGroup.grade}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
                color: VlColors.hint,
              ),
            ),
            const SizedBox(height: 10),
            for (final subject in gradeGroup.subjects) ...[
              Text(
                subject.meta.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: subject.meta.accent,
                ),
              ),
              const SizedBox(height: 8),
              for (final chapter in subject.chapters) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                    ),
                    padding: const EdgeInsets.only(left: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          chapter.chapter,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: VlColors.hint,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final q in chapter.items)
                          _QuestionPreviewCard(
                            question: q,
                            onRemove: () {
                              if (_section == 'saved') {
                                app.removeSavedQuestion(q.id);
                                app.showToast('Removed from saved');
                              } else {
                                app.removeFromVault(q.id);
                                app.showToast('Removed from mistakes');
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _SegTab extends StatelessWidget {
  const _SegTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected ? VlColors.accentBlue : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: selected ? Colors.white : VlColors.hint,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : VlColors.hint,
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

class _QuestionPreviewCard extends StatelessWidget {
  const _QuestionPreviewCard({
    required this.question,
    required this.onRemove,
  });

  final VlQuestion question;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final meta = SubjectMetaCatalog.of(question.subject);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  meta.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: meta.accent,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onRemove,
                child: const Text(
                  'Remove',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: VlColors.accentRed,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            question.question,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: VlColors.text,
              height: 1.4,
            ),
          ),
          if (question.explanation.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(left: 8),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: VlColors.accentGreen.withValues(alpha: 0.40),
                    width: 2,
                  ),
                ),
              ),
              child: Text(
                question.explanation,
                style: const TextStyle(
                  fontSize: 10,
                  color: VlColors.hint,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GradeGroup {
  const _GradeGroup({required this.grade, required this.subjects});
  final String grade;
  final List<_SubjectGroup> subjects;
}

class _SubjectGroup {
  const _SubjectGroup({
    required this.subjectKey,
    required this.meta,
    required this.chapters,
  });
  final String subjectKey;
  final SubjectMeta meta;
  final List<_ChapterGroup> chapters;
}

class _ChapterGroup {
  const _ChapterGroup({required this.chapter, required this.items});
  final String chapter;
  final List<VlQuestion> items;
}

List<_GradeGroup> _groupByCurriculum(List<VlQuestion> questions) {
  final tree = <String, Map<String, Map<String, List<VlQuestion>>>>{};
  for (final q in questions) {
    final grade = '${q.grade ?? '—'}';
    final subjectKey = q.subject.toLowerCase();
    final chapter = q.chapter.isNotEmpty
        ? q.chapter
        : (q.topic.isNotEmpty ? q.topic : 'General');
    tree.putIfAbsent(grade, () => {});
    tree[grade]!.putIfAbsent(subjectKey, () => {});
    tree[grade]![subjectKey]!.putIfAbsent(chapter, () => []);
    tree[grade]![subjectKey]![chapter]!.add(q);
  }

  final grades = tree.keys.toList()
    ..sort((a, b) {
      final ai = int.tryParse(a);
      final bi = int.tryParse(b);
      if (ai != null && bi != null) return ai.compareTo(bi);
      return a.compareTo(b);
    });

  return [
    for (final grade in grades)
      _GradeGroup(
        grade: grade,
        subjects: [
          for (final subjectKey in (tree[grade]!.keys.toList()..sort()))
            _SubjectGroup(
              subjectKey: subjectKey,
              meta: SubjectMetaCatalog.of(subjectKey),
              chapters: [
                for (final chapter
                    in tree[grade]![subjectKey]!.entries)
                  _ChapterGroup(chapter: chapter.key, items: chapter.value),
              ],
            ),
        ],
      ),
  ];
}
