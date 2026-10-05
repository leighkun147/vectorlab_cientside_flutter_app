import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/study_plan.dart';
import '../../models/app_tab.dart';
import '../../state/app_controller.dart';
import 'study_plan_week_map.dart';

/// Profile entry card — opens the weekly / daily plan.
class StudyPlanEntryCard extends ConsumerWidget {
  const StudyPlanEntryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    if (!app.isAuthenticated || app.demoMode) return const SizedBox.shrink();
    final topics = app.studyPlanTopics;
    final chip = _headerChip(app);
    final subtitle = app.studyPlanError ??
        (app.studyPlanWeek == null
            ? 'Open to check this week\'s study plan.'
            : '${topics.length} topics and reviews for this week');

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Material(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.lightImpact();
            ref.read(appControllerProvider).setProfileStudyPlanFocus(true);
          },
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    color: Colors.white.withValues(alpha: 0.04),
                  ),
                  child: const Icon(
                    Icons.menu_book_outlined,
                    size: 18,
                    color: VlColors.accentGreen,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            "This week's plan",
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: VlColors.text,
                            ),
                          ),
                          if (app.studyPlanLoading) ...[
                            const SizedBox(width: 8),
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: VlColors.hint,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (chip.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: VlColors.accentGreen.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            chip.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.4,
                              color: VlColors.accentGreen,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11,
                          height: 1.35,
                          color: VlColors.hint,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: VlColors.hint, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Study-tab card: where you are this week, and a tap into today's topic.
class StudyPlanContinueCard extends ConsumerWidget {
  const StudyPlanContinueCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    if (!app.isAuthenticated || app.demoMode) return const SizedBox.shrink();
    final topics = app.studyPlanTopics;
    if (app.studyPlanLoading && topics.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 16),
        child: _PlanShell(
          child: Text(
            "Loading this week's plan…",
            style: TextStyle(color: VlColors.hint, fontSize: 13),
          ),
        ),
      );
    }
    if (topics.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: _PlanShell(
          child: InkWell(
            onTap: () {
              final ctrl = ref.read(appControllerProvider);
              ctrl.loadStudyPlan();
              ctrl.setProfileStudyPlanFocus(true);
              ctrl.setActiveTab(AppTab.profile);
            },
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "THIS WEEK'S PLAN",
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: VlColors.accentGreen,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Weekly path and today’s sessions',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: VlColors.text,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final cursor = app.studyPlanCursor.clamp(0, topics.length);
    final done = cursor >= topics.length;
    final current = done ? null : topics[cursor];
    final percent = topics.isEmpty
        ? 0
        : ((cursor / topics.length) * 100).round().clamp(0, 100);
    final unfinished = topics.length - cursor;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: _PlanShell(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(done ? '🏆' : '🦊', style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "THIS WEEK'S PLAN",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: VlColors.accentGreen,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        done
                            ? 'Week complete — nice work!'
                            : 'Topic ${cursor + 1} of ${topics.length}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: VlColors.text,
                        ),
                      ),
                      if (!done && current != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          current.displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: VlColors.text,
                          ),
                        ),
                        Text(
                          [
                            if (current.grade != null) 'Grade ${current.grade}',
                            current.subjectLabel,
                          ].join(' · '),
                          style: const TextStyle(fontSize: 10, color: VlColors.hint),
                        ),
                      ],
                      if (done)
                        Text(
                          'You finished all ${topics.length} topics for this week.',
                          style: const TextStyle(fontSize: 11, color: VlColors.hint),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Progress: $percent%    Finished: $cursor · Unfinished: $unfinished',
              style: const TextStyle(fontSize: 11, color: VlColors.text),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: percent / 100,
                minHeight: 6,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                color: VlColors.accentGreen,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (!done)
                  Expanded(
                    child: FilledButton(
                      onPressed: current == null
                          ? null
                          : () {
                              HapticFeedback.mediumImpact();
                              final ctrl = ref.read(appControllerProvider);
                              if (current.isExam) {
                                ctrl.setProfileStudyPlanFocus(true);
                                ctrl.setActiveTab(AppTab.profile);
                                return;
                              }
                              ctrl.openStudyPlanTopic(current);
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: VlColors.accentGreen,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text(
                        'Study next topic',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                if (!done) const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      final ctrl = ref.read(appControllerProvider);
                      ctrl.setProfileStudyPlanFocus(true);
                      ctrl.setActiveTab(AppTab.profile);
                    },
                    icon: const Icon(Icons.map_outlined, size: 16),
                    label: const Text(
                      'View map',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: VlColors.text,
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Full plan: Weekly path and today's Daily sessions.
class StudyPlanScreen extends ConsumerWidget {
  const StudyPlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final week = app.studyPlanWeek;
    final topics = app.studyPlanTopics;
    final hasTimetable = weekHasDailySchedule(week);
    final view = hasTimetable && app.studyPlanView == 'week' ? 'week' : 'path';
    final chip = _headerChip(app);
    final cursor = app.studyPlanCursor.clamp(0, topics.length);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => ref
                        .read(appControllerProvider)
                        .setProfileStudyPlanFocus(false),
                    icon: const Icon(Icons.arrow_back, size: 18),
                    color: VlColors.hint,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Study plan',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: VlColors.text,
                      ),
                    ),
                  ),
                  if (app.studyPlanLoading)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: VlColors.hint,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: VlColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (chip.isNotEmpty)
                      Text(
                        chip.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: VlColors.accentGreen,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      week == null
                          ? 'Study plan is not uploaded yet for your grade and season.'
                          : '$cursor of ${topics.length} finished',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: VlColors.text,
                      ),
                    ),
                    if (week != null)
                      Text(
                        '${topics.length} topics and reviews for this week',
                        style: const TextStyle(fontSize: 11, color: VlColors.hint),
                      ),
                    if (week?['is_exam_week'] == true) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Exam week — focus on assigned model exams.',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.amber.shade300,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (hasTimetable && week != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  child: Row(
                    children: [
                      _ViewTab(
                        label: 'Weekly',
                        active: view == 'path',
                        onTap: () => ref
                            .read(appControllerProvider)
                            .setStudyPlanView('path'),
                      ),
                      _ViewTab(
                        label: 'Daily',
                        active: view == 'week',
                        onTap: () => ref
                            .read(appControllerProvider)
                            .setStudyPlanView('week'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: GestureDetector(
            onHorizontalDragEnd: hasTimetable
                ? (details) {
                    final vx = details.primaryVelocity ?? 0;
                    if (vx > 280 && view == 'path') {
                      ref.read(appControllerProvider).setStudyPlanView('week');
                    } else if (vx < -280 && view == 'week') {
                      ref.read(appControllerProvider).setStudyPlanView('path');
                    }
                  }
                : null,
            child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              if (app.studyPlanError != null)
                _ErrorBanner(
                  message: app.studyPlanError!,
                  onRetry: () => ref.read(appControllerProvider).loadStudyPlan(),
                ),
              if (!app.studyPlanLoading &&
                  app.studyPlanError == null &&
                  week == null)
                const _EmptyNote(
                  'Study plan is not uploaded yet for your grade and season.',
                ),
              if (week != null && topics.isEmpty && !app.studyPlanLoading)
                const _EmptyNote('No topics assigned this week.'),
              if (week != null && topics.isNotEmpty && view == 'week')
                _DailyList(
                  week: week,
                  topics: topics,
                  cursor: cursor,
                ),
              if (week != null && topics.isNotEmpty && view != 'week')
                StudyPlanWeekMap(
                  topics: topics,
                  cursor: cursor,
                  foxFrom: app.studyPlanFoxFrom,
                  foxTo: app.studyPlanFoxTo,
                  onFoxRunDone: () =>
                      ref.read(appControllerProvider).clearStudyPlanFoxRun(),
                  onOpenTopic: (topic) => ref
                      .read(appControllerProvider)
                      .openStudyPlanTopic(topic),
                ),
            ],
          ),
          ),
        ),
      ],
    );
  }
}

class _DailyList extends ConsumerWidget {
  const _DailyList({
    required this.week,
    required this.topics,
    required this.cursor,
  });

  final Map<String, dynamic> week;
  final List<StudyPlanTopic> topics;
  final int cursor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayKey = eatWeekdayKey();
    final columns = buildWeekTimetable(week, topics);
    final today = columns.cast<StudyPlanDay?>().firstWhere(
          (c) => c?.dayKey == todayKey,
          orElse: () => columns.isEmpty ? null : columns.first,
        );
    final dayLabel = eatDayLabel(todayKey);
    final sessions = (today?.sessions ?? const <StudyPlanSession>[])
        .where((s) => s.olympiad || s.topics.isNotEmpty)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Today is $dayLabel',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: VlColors.text,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          sessions.isEmpty
              ? 'No study sessions scheduled for today.'
              : '${sessions.length} sessions today — tap a topic to study.',
          style: const TextStyle(fontSize: 11, color: VlColors.hint),
        ),
        const SizedBox(height: 12),
        if (sessions.isEmpty)
          const _EmptyNote('No sessions listed for today — check Weekly.')
        else
          for (final session in sessions)
            if (session.olympiad)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: const Color(0xFFFBBF24).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      ref.read(appControllerProvider).openOlympiadFromPlan();
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFFFBBF24).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        'Olympiad · Session ${session.session}\n${(session.label ?? '').replaceAll(r'\n', '\n')}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.amber.shade100,
                        ),
                      ),
                    ),
                  ),
                ),
              )
            else
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: VlColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SESSION ${session.session}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: VlColors.accentGreen,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final topic in session.topics)
                      _DailyTopicButton(
                        topic: topic,
                        done: topic.pathIndex >= 0 && topic.pathIndex < cursor,
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          ref
                              .read(appControllerProvider)
                              .openStudyPlanTopic(topic);
                        },
                      ),
                  ],
                ),
              ),
      ],
    );
  }
}

class _DailyTopicButton extends StatelessWidget {
  const _DailyTopicButton({
    required this.topic,
    required this.done,
    required this.onTap,
  });

  final StudyPlanTopic topic;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: done
            ? VlColors.accentGreen.withValues(alpha: 0.15)
            : Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: done
                    ? VlColors.accentGreen.withValues(alpha: 0.28)
                    : Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: Row(
              children: [
                if (done) ...[
                  const Icon(Icons.check, size: 16, color: VlColors.accentGreen),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        topic.subjectLabel.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: VlColors.hint,
                        ),
                      ),
                      Text(
                        topic.displayTitle,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: done ? VlColors.accentGreen : VlColors.text,
                        ),
                      ),
                    ],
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

class _ViewTab extends StatelessWidget {
  const _ViewTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? VlColors.accentGreen.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: active ? VlColors.accentGreen : VlColors.hint,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlanShell extends StatelessWidget {
  const _PlanShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: child,
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: VlColors.hint),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VlColors.accentRed.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VlColors.accentRed.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: Color(0xFFFCA5A5)),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

String _headerChip(AppController app) {
  final curriculum = app.curriculum;
  if (curriculum == null) return '';
  final period = periodLabel(
    app.studyPlanMeta?['plan_period']?.toString() ??
        resolvePlanPeriod(
          curriculum['period']?.toString(),
          app.userProfile.grade,
        ),
  );
  final week = (curriculum['week_label'] ?? 'This week').toString();
  return '$period · $week';
}
