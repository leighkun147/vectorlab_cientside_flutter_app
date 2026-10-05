import 'package:flutter_test/flutter_test.dart';
import 'package:vectorlab_cientside_flutter_app/data/academic/academic_keys.dart';
import 'package:vectorlab_cientside_flutter_app/data/chapters_repository.dart';
import 'package:vectorlab_cientside_flutter_app/data/credit_wallet.dart';
import 'package:vectorlab_cientside_flutter_app/data/question_bank_counts.dart';
import 'package:vectorlab_cientside_flutter_app/data/roadmap_assets.dart';
import 'package:vectorlab_cientside_flutter_app/data/roadmap_layout.dart';
import 'package:vectorlab_cientside_flutter_app/models/study_models.dart';

void main() {
  test('learning-card and question keys match the R2 layout', () {
    const topics = [
      TopicNode(
        label: '1.1 Relations',
        isHub: true,
        hasParentPack: true,
        electrons: ['1.1.1 Domain', '1.1.2 Range'],
      ),
    ];

    expect(
      buildLearnKey(
        grade: 10,
        subjectKey: 'mathematics',
        subjectLabel: 'Mathematics',
        unit: 'Unit 1',
        topic: '1.1 Relations',
        topics: topics,
      ),
      'learning_cards/Grade 10/Mathematics/Unit 1/1.1 Relations/1.1 Relations.json',
    );
    expect(
      buildMcqKey(
        grade: 10,
        subjectKey: 'mathematics',
        subjectLabel: 'Mathematics',
        unit: 'Unit 1',
        topic: '1.1.1 Domain',
        topics: topics,
      ),
      'mcq/Grade 10/Mathematics/Unit 1/1.1 Relations/1.1.1 Domain.json',
    );
    expect(
      buildMcqKey(
        grade: 12,
        subjectKey: 'english',
        subjectLabel: 'English',
        unit: 'Unit 2',
        topic: 'Grammar',
      ),
      'mcq/Grade 12/English/Grammar.json',
    );
    expect(
      buildLearnKey(
        grade: 11,
        subjectKey: 'english',
        unit: 'Reading Comprehension',
        topic: 'Passage A',
      ),
      'learning_cards/Grade 11/English/Reading Comprehension/Passage A.json',
    );
  });

  test('boot chapters stay in memory and list topic nodes', () {
    final repo = ChaptersRepository();
    repo.hydrateFromBoot({
      'Grade 10': {
        'Mathematics': {
          'Unit 1': {
            '1.1 Relations': ['1.1 Relations', '1.1.1 Domain'],
          },
        },
        'Biology': {
          'Unit 1': ['Cell'],
        },
      },
    });

    expect(repo.grades(), [10]);
    final subjects = repo.subjectsForGrade(10);
    expect(subjects.map((s) => s.key), containsAll(['mathematics', 'biology']));
    final chapters = repo.chaptersFor('mathematics', 10);
    expect(chapters, isNotEmpty);
    expect(chapters.first.topicNodes.first.isHub, isTrue);
    expect(chapters.first.topicNodes.first.electrons, ['1.1.1 Domain']);

    final layout = buildRoadLayout(chapters.first.topicNodes);
    expect(layout.nodes, isNotEmpty);
    expect(layout.height, greaterThan(0));
    expect(RoadmapAssets.backgroundFor('mathematics'), contains('bg_math'));
    expect(RoadmapAssets.nodeFor('current'), contains('node_current'));
  });

  test('question bank counts come from the boot blob, not a users write', () {
    final n = countAvailableFromBank(
      bank: {
        'grades': {
          '10': {
            'mathematics': {
              'Unit 1': {
                '1.1 Relations': 12,
                '1.1.1 Domain': 4,
              },
            },
          },
        },
      },
      grade: 10,
      subject: 'Mathematics',
      chapter: 'Unit 1',
      subChapter: '1.1.1 Domain',
    );
    expect(n, 4);
  });

  test('session XP is a pending delta, and profile fields ride the same sync', () {
    final w = CreditWallet();
    w.applySessionDelta(
      xpEarned: 30,
      sprintsDelta: 1,
      correctCount: 3,
      wrongCount: 1,
      sessionType: 'sprint',
      timestamp: '2026-10-04T09:00:00.000Z',
    );
    w.queueProfileFields({'name': 'Liya', 'grade': 11});

    final payload = w.buildSyncPayload(reserveReload: false);
    expect(payload['xpDelta'], 30);
    expect(payload['sprintsDelta'], 1);
    expect(payload['profileFields'], {'name': 'Liya', 'grade': 11});
    final deltas = payload['deltas'] as Map<String, dynamic>;
    final hist = deltas['consecutiveHistory'] as List;
    expect(hist.first, '0,2026-10-04T09:00:00.000Z');
    expect(hist.where((e) => '$e'.startsWith('1,')), hasLength(3));

    final decision = w.resolveProfileSyncDecision(dbCreditsBalance: 100);
    expect(decision.shouldSync, isFalse);

    w.pendingCreditsSpent = 20;
    expect(
      w.resolveProfileSyncDecision(dbCreditsBalance: 100).shouldSync,
      isTrue,
    );
  });
}
