import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vectorlab_cientside_flutter_app/core/config/api_config.dart';
import 'package:vectorlab_cientside_flutter_app/data/exams_catalog_repository.dart';
import 'package:vectorlab_cientside_flutter_app/data/study_plan.dart';
import 'package:vectorlab_cientside_flutter_app/features/community/h2h_rivalry.dart';
import 'package:vectorlab_cientside_flutter_app/features/shell/welcome_line.dart';

ExamGrade _grade(String label, int? number) {
  return ExamGrade(
    key: label,
    label: label,
    gradeNum: number,
    sections: const [],
    bundleCount: 1,
  );
}

void main() {
  test('exam grades list 9 then 10 then 11 then 12', () {
    final sorted = sortExamGradesForProfile(
      [
        _grade('Grade 12', 12),
        _grade('Grade 9', 9),
        _grade('Grade 10', 10),
        _grade('Grade 11', 11),
      ],
      12,
    );
    expect(sorted.map((g) => g.gradeNum).toList(), [9, 10, 11, 12]);
  });

  test('exam grades sort from the label when the number field is missing', () {
    final sorted = sortExamGradesForProfile(
      [
        _grade('Grade 12', null),
        _grade('Grade 9', null),
        _grade('Grade 11', null),
        _grade('Grade 10', null),
      ],
      null,
    );
    expect(sorted.map((g) => g.label).toList(), [
      'Grade 9',
      'Grade 10',
      'Grade 11',
      'Grade 12',
    ]);
  });

  test('a guest is welcomed without back', () {
    expect(welcomeGreeting(name: 'Guest', returning: false), 'Welcome, Guest');
    expect(welcomeGreeting(name: '  ', returning: false), 'Welcome, Student');
    expect(
      welcomeGreeting(name: 'Leykun', returning: true),
      'Welcome back, Leykun',
    );
  });

  test('a different Telegram account opens the phone page, not the embed', () {
    final uri = Uri.parse(ApiConfig.freshTelegramAuthUrl());
    expect(uri.host, 'oauth.telegram.org');
    expect(uri.path, '/auth');
    expect(uri.queryParameters.containsKey('embed'), isFalse);
    expect(uri.queryParameters['bot_id'], '8890029116');
    expect(uri.queryParameters['request_access'], 'write');
    expect(
      uri.queryParameters['origin'],
      'https://vectorlab-backend-cloudflare.vectorlabs-dev.workers.dev',
    );
    expect(
      uri.queryParameters['return_to'],
      contains('/auth/telegram-login'),
    );
  });

  test('study plan lookup uses the current grade, stream, and week', () {
    final lookup = StudyPlanLookup.resolve(
      grade: 12,
      studyStream: 'natural',
      curriculum: {
        'period': 'semester_2',
        'effective_week_index': 4,
      },
    );
    expect(lookup, isNotNull);
    expect(lookup!.grade, 12);
    expect(lookup.stream, 'natural');
    expect(lookup.weekIndex, 4);
    expect(lookup.slotKey, 'grade_12_natural_science_matric_prep');
  });

  testWidgets('you is on the left edge and the rival is on the right edge', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: H2hScoreBar(
            youLabel: 'You',
            youScore: 2,
            rivalLabel: 'Sara',
            rivalScore: 1,
            centerLabel: '3/5',
          ),
        ),
      ),
    );

    final bar = tester.getRect(find.byType(H2hScoreBar));
    final you = tester.getRect(find.text('You'));
    final rival = tester.getRect(find.text('Sara'));

    expect(you.left - bar.left, lessThan(24));
    expect(bar.right - rival.right, lessThan(24));
    expect(rival.left, greaterThan(bar.center.dx));
    expect(you.right, lessThan(bar.center.dx));
  });

  testWidgets('match found puts you on the left and the rival on the right', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: H2hMatchFound(
            youName: 'Guest',
            rivalName: 'Sara',
            rivalGradeLabel: 'Grade 12',
            detail: '5 Q · Biology',
            busy: false,
            onStart: () {},
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    final card = tester.getRect(find.text('MATCH FOUND'));
    final you = tester.getRect(find.text('You'));
    final rival = tester.getRect(find.text('@Sara'));
    final width = tester.getSize(find.byType(H2hMatchFound)).width;

    expect(you.left, lessThan(width * 0.25));
    expect(width - rival.right, lessThan(48));
    expect(rival.left, greaterThan(card.left + width * 0.45));
  });
}
