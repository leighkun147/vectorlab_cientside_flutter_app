/// Local simulated Head-to-Head duel engine — Flutter port of TMA `h2hLocalDuel.js`.
/// No `h2h_matches` row; outcome stays on-device until profile/session sync.
library;

import 'dart:math';

const int kH2hQuestionTimeoutSec = 120;
const int kH2hPointsFirstCorrect = 3;
const int kH2hPointsWrongPenalty = 2;
const int kH2hXpWin = 5;
const int kH2hXpDraw = 5;

const double _botForfeitChance = 0.05;
const int _botForfeitDelaySec = 6;

const _tierRanges = <String, Map<String, List<num>>>{
  'novice': {
    'accuracy': [0.35, 0.55],
    'latency': [25, 55],
  },
  'solid': {
    'accuracy': [0.55, 0.78],
    'latency': [18, 40],
  },
  'elite': {
    'accuracy': [0.82, 0.98],
    'latency': [12, 32],
  },
};

const _subjectLatencyMult = <String, double>{
  'mathematics': 1.45,
  'math': 1.45,
  'physics': 1.25,
  'chemistry': 1.1,
  'biology': 0.75,
  'history': 0.8,
  'geography': 0.85,
  'english': 0.9,
  'economics': 1.0,
  'civics': 0.85,
};

final _rng = Random();

double _randBetween(num min, num max) =>
    min + _rng.nextDouble() * (max - min);

int _randInt(int min, int max) =>
    min + _rng.nextInt((max - min + 1).clamp(1, 1 << 30));

class H2hBotPlan {
  const H2hBotPlan({
    required this.correct,
    required this.times,
    this.accuracyRate = 0.6,
    this.cleverness = 'solid',
  });

  final List<bool> correct;
  final List<int> times;
  final double accuracyRate;
  final String cleverness;

  factory H2hBotPlan.fromJson(Map<String, dynamic>? raw, {int? count}) {
    if (raw == null) {
      return generateBotPlan(questionCount: count ?? 10);
    }
    final correctRaw = raw['correct'];
    final timesRaw = raw['times'];
    final correct = <bool>[];
    final times = <int>[];
    if (correctRaw is List) {
      for (final e in correctRaw) {
        correct.add(e == true || e == 1 || '$e' == 'true');
      }
    }
    if (timesRaw is List) {
      for (final e in timesRaw) {
        times.add(int.tryParse('$e') ?? 30);
      }
    }
    if (count != null && correct.length == count && times.length == count) {
      return H2hBotPlan(
        correct: correct,
        times: times,
        accuracyRate:
            double.tryParse('${raw['accuracyRate']}') ?? 0.6,
        cleverness: raw['cleverness']?.toString() ?? 'solid',
      );
    }
    return generateBotPlan(
      cleverness: raw['cleverness']?.toString(),
      subject: raw['subject']?.toString(),
      questionCount: count ?? correct.length.clamp(5, 20),
    );
  }
}

H2hBotPlan generateBotPlan({
  String? cleverness,
  String? subject,
  int questionCount = 10,
}) {
  final tier =
      _tierRanges.containsKey(cleverness) ? cleverness! : 'solid';
  final n = questionCount.clamp(5, 20);
  final ranges = _tierRanges[tier]!;
  final accuracyRate =
      _randBetween(ranges['accuracy']![0], ranges['accuracy']![1]);
  final latMult =
      _subjectLatencyMult[subject?.toLowerCase().trim() ?? ''] ?? 1.0;
  final latMin =
      (ranges['latency']![0] * latMult).round().clamp(8, 110);
  final latMax =
      (ranges['latency']![1] * latMult).round().clamp(8, 110);
  final lo = latMin <= latMax ? latMin : latMax;
  final hi = latMin <= latMax ? latMax : latMin;

  final correct = <bool>[];
  final times = <int>[];
  for (var i = 0; i < n; i++) {
    correct.add(_rng.nextDouble() < accuracyRate);
    times.add(_randInt(lo, hi));
  }
  return H2hBotPlan(
    correct: correct,
    times: times,
    accuracyRate: (accuracyRate * 1000).round() / 1000,
    cleverness: tier,
  );
}

class H2hLocalMatch {
  H2hLocalMatch({
    required this.id,
    required this.status,
    required this.grade,
    required this.subject,
    required this.chapter,
    required this.questionCount,
    required this.questionIds,
    required this.humanScore,
    required this.botScore,
    required this.currentIndex,
    required this.questionStartedAt,
    required this.startedAt,
    this.completedAt,
    this.questionTimeoutSec = kH2hQuestionTimeoutSec,
    this.currentRoundResolved = false,
    this.currentRound,
    List<Map<String, dynamic>>? rounds,
    this.opponent,
    this.xpAwarded = 0,
    this.xpGained = 0,
    this.botForfeitAt,
    this.botForfeited = false,
    required this.plan,
  }) : rounds = rounds ?? <Map<String, dynamic>>[];

  final String id;
  String status;
  final int grade;
  final String subject;
  final String chapter;
  final int questionCount;
  final List<String> questionIds;
  int humanScore;
  int botScore;
  int currentIndex;
  DateTime questionStartedAt;
  final DateTime startedAt;
  DateTime? completedAt;
  final int questionTimeoutSec;
  bool currentRoundResolved;
  Map<String, dynamic>? currentRound;
  final List<Map<String, dynamic>> rounds;
  final Map<String, dynamic>? opponent;
  int xpAwarded;
  int xpGained;
  final int? botForfeitAt;
  bool botForfeited;
  final H2hBotPlan plan;

  Map<String, dynamic> toPreviewMap() => {
        'id': id,
        'status': status,
        'opponent': opponent,
        'subject': subject,
        'chapter': chapter,
        'questionCount': questionCount,
        'question_ids': questionIds,
        'human_score': humanScore,
        'bot_score': botScore,
        'current_index': currentIndex,
        'bot_forfeited': botForfeited,
        'xp_gained': xpGained,
      };
}

({int humanXp, int botXp}) computeXpGains(H2hLocalMatch match) {
  if (match.botForfeited) {
    return (humanXp: kH2hXpWin, botXp: 0);
  }
  if (match.humanScore > match.botScore) {
    return (humanXp: kH2hXpWin, botXp: 0);
  }
  if (match.botScore > match.humanScore) {
    return (humanXp: 0, botXp: kH2hXpWin);
  }
  return (humanXp: kH2hXpDraw, botXp: kH2hXpDraw);
}

int _pointsForReason(String reason) {
  if (reason == 'correct') return kH2hPointsFirstCorrect;
  if (reason == 'wrong_penalty') return kH2hPointsWrongPenalty;
  return 0;
}

H2hLocalMatch createLocalMatch({
  required String id,
  required Map<String, dynamic> ghost,
  required int grade,
  required String subject,
  required String chapter,
  required List<String> questionIds,
  H2hBotPlan? botPlan,
}) {
  final count = questionIds.length;
  final plan = botPlan != null &&
          botPlan.correct.length == count &&
          botPlan.times.length == count
      ? botPlan
      : generateBotPlan(
          cleverness: ghost['bot_cleverness']?.toString(),
          subject: subject,
          questionCount: count,
        );
  int? botForfeitAt;
  if (count > 1 && _rng.nextDouble() < _botForfeitChance) {
    botForfeitAt = 1 + _rng.nextInt(count - 1);
  }
  final now = DateTime.now().toUtc();
  return H2hLocalMatch(
    id: id,
    status: 'live',
    grade: grade,
    subject: subject,
    chapter: chapter,
    questionCount: count,
    questionIds: questionIds,
    humanScore: 0,
    botScore: 0,
    currentIndex: 0,
    questionStartedAt: now,
    startedAt: now,
    opponent: ghost,
    botForfeitAt: botForfeitAt,
    plan: plan,
  );
}

void _writeRound(H2hLocalMatch match, Map<String, dynamic> round) {
  match.rounds.add(round);
  match.currentRound = round;
  match.currentRoundResolved = true;
}

void _applyScore(H2hLocalMatch match, String? winner, int points) {
  if (points <= 0) return;
  if (winner == 'human') match.humanScore += points;
  if (winner == 'bot') match.botScore += points;
}

H2hLocalMatch _advanceOrComplete(H2hLocalMatch match) {
  final nextIndex = match.currentIndex + 1;
  if (nextIndex >= match.questionCount) {
    match.status = 'completed';
    match.completedAt = DateTime.now().toUtc();
    return match;
  }
  match.currentIndex = nextIndex;
  match.questionStartedAt = DateTime.now().toUtc();
  match.currentRoundResolved = false;
  match.currentRound = null;
  return match;
}

H2hLocalMatch advanceLocalMatch(H2hLocalMatch match) {
  if (match.status != 'live') return match;
  if (!match.currentRoundResolved) return match;
  return _advanceOrComplete(match);
}

H2hLocalMatch _completeBotForfeit(H2hLocalMatch match) {
  match.status = 'completed';
  match.botForfeited = true;
  match.completedAt = DateTime.now().toUtc();
  return match;
}

/// Call every ~250ms while phase === live.
H2hLocalMatch tickLocalMatch(H2hLocalMatch match) {
  if (match.status != 'live' || match.currentRoundResolved) return match;

  final qIndex = match.currentIndex;
  final elapsed =
      DateTime.now().toUtc().difference(match.questionStartedAt).inMilliseconds /
          1000.0;

  final botSec = qIndex < match.plan.times.length
      ? match.plan.times[qIndex].toDouble()
      : 30.0;
  final plannedCorrect = qIndex < match.plan.correct.length &&
      match.plan.correct[qIndex];
  final forfeitAt = match.botForfeitAt;

  if (forfeitAt != null &&
      qIndex >= forfeitAt &&
      elapsed >= _botForfeitDelaySec) {
    return _completeBotForfeit(match);
  }

  if (elapsed >= kH2hQuestionTimeoutSec) {
    _writeRound(match, {
      'q_index': qIndex,
      'winner': 'none',
      'first_actor': null,
      'human_correct': null,
      'bot_planned_correct': plannedCorrect,
      'reason': 'timeout',
      'resolved_at': DateTime.now().toUtc().toIso8601String(),
    });
    return match;
  }

  if (elapsed >= botSec) {
    final winner = plannedCorrect ? 'bot' : 'human';
    final reason = plannedCorrect ? 'correct' : 'wrong_penalty';
    _writeRound(match, {
      'q_index': qIndex,
      'winner': winner,
      'first_actor': 'bot',
      'human_correct': null,
      'bot_planned_correct': plannedCorrect,
      'reason': reason,
      'resolved_at': DateTime.now().toUtc().toIso8601String(),
    });
    _applyScore(match, winner, _pointsForReason(reason));
    return match;
  }

  return match;
}

({H2hLocalMatch match, bool alreadyResolved}) submitHumanAnswerLocal(
  H2hLocalMatch match, {
  required int questionIndex,
  required String result,
}) {
  if (match.status != 'live') {
    return (match: match, alreadyResolved: true);
  }
  if (questionIndex != match.currentIndex || match.currentRoundResolved) {
    return (match: match, alreadyResolved: true);
  }
  final humanCorrect = result.toLowerCase() == 'correct';
  final plannedCorrect = questionIndex < match.plan.correct.length &&
      match.plan.correct[questionIndex];
  final winner = humanCorrect ? 'human' : 'bot';
  final reason = humanCorrect ? 'correct' : 'wrong_penalty';
  _writeRound(match, {
    'q_index': questionIndex,
    'winner': winner,
    'first_actor': 'human',
    'human_correct': humanCorrect,
    'bot_planned_correct': plannedCorrect,
    'reason': reason,
    'resolved_at': DateTime.now().toUtc().toIso8601String(),
  });
  _applyScore(match, winner, _pointsForReason(reason));
  return (match: match, alreadyResolved: false);
}

H2hLocalMatch abandonLocalMatch(H2hLocalMatch match) {
  if (match.status == 'completed' || match.status == 'abandoned') {
    return match;
  }
  match.status = 'abandoned';
  match.completedAt = DateTime.now().toUtc();
  return match;
}

({H2hLocalMatch match, Map<String, dynamic>? profileDelta}) finalizeLocalMatch(
  H2hLocalMatch match,
) {
  if (match.status != 'completed' || match.xpAwarded != 0) {
    return (match: match, profileDelta: null);
  }
  final gains = computeXpGains(match);
  final humanWon =
      match.botForfeited || match.humanScore > match.botScore;
  match.xpAwarded = 1;
  match.xpGained = gains.humanXp;
  return (
    match: match,
    profileDelta: {
      'xpDelta': gains.humanXp,
      'battlesWonDelta': humanWon ? 1 : 0,
      'won': humanWon,
      'h2hWin': humanWon,
      'lastSessionType': 'h2h',
    },
  );
}

String makeLocalMatchId() {
  final bytes = List<int>.generate(4, (_) => _rng.nextInt(256));
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return 'LH${hex.toUpperCase()}';
}
