import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:vectorlab_cientside_flutter_app/data/exams_catalog_repository.dart';
import 'package:vectorlab_cientside_flutter_app/data/chapters_repository.dart';
import 'package:vectorlab_cientside_flutter_app/data/topic_progress.dart';

void main() {
  test('parseExamCatalog reads TMA model_exams_structure v2', () {
    final path =
        '/home/leykun/Documents/VECTORLABS-TECHNOLOGIES /vectorlab--telegram /client-side code/model_exams_structure.json';
    final raw = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
    final grades = parseExamCatalog(raw);
    expect(grades, isNotEmpty);
    expect(grades.first.sections, isNotEmpty);
    expect(isExamCatalogV2(raw), isTrue);

    final g9 = grades.where((g) => g.gradeNum == 9).toList();
    expect(g9, isNotEmpty);
    final subjects = g9.first.sections.first.subjects;
    expect(subjects, isNotEmpty);
    expect(subjects.first.bundles, isNotEmpty);
    expect(subjects.first.bundleGroups, isNotEmpty);
  });

  test('nestedTopicsFromUnit builds hubs', () {
    final nodes = ChaptersRepository.nestedTopicsFromUnit({
      '1.1 Relations': ['1.1 Relations', '1.1.1 Domain', '1.1.2 Range'],
      '1.2 Functions': [],
    });
    expect(nodes.length, 2);
    expect(nodes.first.isHub, isTrue);
    expect(nodes.first.electrons, ['1.1.1 Domain', '1.1.2 Range']);
    expect(nodes.first.hasParentPack, isTrue);
    expect(nodes.last.isHub, isFalse);

    final ordered = orderedLearnLabels(nodes);
    expect(ordered.first, '1.1 Relations');
    expect(ordered.contains('1.1.1 Domain'), isTrue);
  });

  test('resolveNodeState locks future topics', () {
    const ordered = ['a', 'b', 'c'];
    final progress = resolveOrderedProgress(
      orderedLabels: ordered,
      completedLabels: {'a'},
    );
    expect(progress.current, 'b');
    expect(
      resolveNodeState(
        topicLabel: 'a',
        completedSet: progress.completed,
        currentTopic: progress.current,
        orderedLabels: ordered,
      ),
      'completed',
    );
    expect(
      resolveNodeState(
        topicLabel: 'b',
        completedSet: progress.completed,
        currentTopic: progress.current,
        orderedLabels: ordered,
      ),
      'current',
    );
    expect(
      resolveNodeState(
        topicLabel: 'c',
        completedSet: progress.completed,
        currentTopic: progress.current,
        orderedLabels: ordered,
      ),
      'locked',
    );
  });
}
