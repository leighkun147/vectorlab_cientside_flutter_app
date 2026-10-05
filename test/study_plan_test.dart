import 'package:flutter_test/flutter_test.dart';
import 'package:vectorlab_cientside_flutter_app/data/study_plan.dart';

void main() {
  test('grade 12 semester resolves to matric prep slot', () {
    expect(
      resolvePlanSlotKey(12, 'social', 'semester_1'),
      'grade_12_social_science_matric_prep',
    );
    expect(
      resolvePlanSlotKey(10, 'default', 'semester_1'),
      'grade_10_common_semester_1',
    );
  });

  test('daily schedule is the ordered week path and today column', () {
    final week = {
      'subjects': {
        'Biology': {
          'new_topics': [
            {
              'chapter': 'Unit 1',
              'subchapter': 'Cell',
              'unit': 'Unit 1',
              'grade': 10,
            },
            {
              'chapter': 'Unit 2',
              'subchapter': 'Genetics',
              'unit': 'Unit 2',
              'grade': 10,
            },
          ],
        },
      },
      'daily_schedule': {
        'monday': [
          {
            'session': 1,
            'topics': [
              {'subject': 'Biology', 'label': 'Cell'},
            ],
          },
        ],
        'tuesday': [
          {
            'session': 1,
            'topics': [
              {'subject': 'Biology', 'label': 'Genetics'},
            ],
          },
          {'session': 3, 'olympiad': true, 'label': 'Arena'},
        ],
      },
    };

    final topics = flattenPlanTopics(week);
    expect(topics.map((t) => t.displayTitle).toList(), ['Cell', 'Genetics']);
    expect(topics.first.chapter, 'Unit 1');
    expect(topics.first.pathIndex, 0);

    final days = buildWeekTimetable(week, topics);
    final tuesday = days.firstWhere((d) => d.dayKey == 'tuesday');
    expect(tuesday.sessions.length, 2);
    expect(tuesday.sessions.last.olympiad, isTrue);
    expect(tuesday.sessions.first.topics.single.displayTitle, 'Genetics');
    expect(tuesday.sessions.first.topics.single.pathIndex, 1);
  });

  test('same-week progress never moves backward', () {
    const older = StudyPlanProgress(
      slotKey: 'grade_10_common_semester_1',
      weekIndex: 3,
      index: 4,
      updatedAt: 2000000000000,
    );
    const newerLower = StudyPlanProgress(
      slotKey: 'grade_10_common_semester_1',
      weekIndex: 3,
      index: 1,
      updatedAt: 2000000000001,
    );
    expect(pickStudyPlanProgress(newerLower, older)?.index, 4);

    const nextWeek = StudyPlanProgress(
      slotKey: 'grade_10_common_semester_1',
      weekIndex: 4,
      index: 0,
      updatedAt: 2000000000002,
    );
    expect(pickStudyPlanProgress(nextWeek, older)?.weekIndex, 4);
  });

  test('Addis Ababa weekday is UTC+3', () {
    // Sunday 22:30 UTC is Monday 01:30 in Addis Ababa.
    final mondayMorning = DateTime.utc(2026, 10, 4, 22, 30);
    expect(eatWeekdayKey(mondayMorning), 'monday');
  });
}
