import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../data/question_pack_service.dart';
import '../../data/subject_meta.dart';
import '../../models/app_tab.dart';
import '../../models/question.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../study/widgets/grade_carousel.dart';
import '../study/widgets/practice_question.dart';
import 'h2h_local_duel.dart';

/// Mirrors TMA `HeadToHeadHub` — pick-ghost → questions-by-ids → local duel.
class HeadToHeadHub extends ConsumerStatefulWidget {
  const HeadToHeadHub({super.key, this.defaultExpanded = true});

  final bool defaultExpanded;

  @override
  ConsumerState<HeadToHeadHub> createState() => _HeadToHeadHubState();
}

class _HeadToHeadHubState extends ConsumerState<HeadToHeadHub> {
  static const _minQ = 5;
  static const _maxQ = 20;
  static const _searchMinMs = 3000;
  static const _foundIdleLeaveMs = 5000;
  static const _idleLeavePenaltyStrike = 3;
  static const _idleLeavePenaltyCredits = 2;
  static const _rivalDeclineChance = 0.1;
  static const _markMs = 1000;
  static const _tickMs = 250;

  late bool _expanded;
  String _phase = 'config';
  String? _subjectKey;
  String? _chapterName;
  int _questionCount = 10;
  bool _bankRefreshArmed = false;
  bool _busy = false;
  List<VlQuestion> _questions = [];
  int _index = 0;
  int? _selected;
  bool _locked = false;
  int _youScore = 0;
  int _rivalScore = 0;
  String _rivalName = 'Rival';
  Map<String, dynamic>? _match;
  Map<String, dynamic>? _pendingDuel;
  H2hLocalMatch? _localMatch;
  bool _liveApi = false;
  int? _availableCount;
  bool _countingAvailable = false;
  int _idleLeaveCount = 0;
  bool _startIntent = false;
  Timer? _idleLeaveTimer;
  Timer? _tickTimer;
  Timer? _advanceTimer;
  String? _declineName;
  int? _idlePenaltyDeducted;
  String? _idlePenaltyError;
  String? _roundLabel;
  final _battleRev = ValueNotifier<int>(0);
  bool _battleRouteOpen = false;

  AppController? _app;

  @override
  void initState() {
    super.initState();
    _expanded = widget.defaultExpanded;
    _app = ref.read(appControllerProvider);
    _app!.pushBackHandler(_onAndroidBack);
  }

  @override
  void dispose() {
    _app?.removeBackHandler(_onAndroidBack);
    _app = null;
    _idleLeaveTimer?.cancel();
    _tickTimer?.cancel();
    _advanceTimer?.cancel();
    _battleRev.dispose();
    super.dispose();
  }

  bool _onAndroidBack() {
    final app = ref.read(appControllerProvider);
    if (app.activeTab != AppTab.community) return false;
    if (_phase == 'config') return false;
    if (_phase == 'live' ||
        _phase == 'result' ||
        _phase == 'found' ||
        _phase == 'searching' ||
        _phase == 'declined' ||
        _phase == 'idle_penalty') {
      unawaited(_reset());
      return true;
    }
    return false;
  }

  int get _maxSelectable {
    final available = _availableCount;
    if (available == null) return _maxQ;
    return available.clamp(_minQ, _maxQ);
  }

  List<String> _extractQuestionIds(
    Map<String, dynamic>? data,
    Map<String, dynamic>? match,
  ) {
    List<String> from(dynamic raw) {
      if (raw is! List) return const [];
      return [
        for (final e in raw)
          if ('$e'.trim().isNotEmpty) '$e'.trim(),
      ];
    }

    final fromData = from(data?['questionIds'] ?? data?['question_ids']);
    if (fromData.isNotEmpty) return fromData;
    final fromMatch = from(match?['questionIds'] ?? match?['question_ids']);
    if (fromMatch.isNotEmpty) return fromMatch;
    return const [];
  }

  Future<void> _refreshAvailableCount() async {
    final app = ref.read(appControllerProvider);
    final subject = _subjectKey;
    final chapter = _chapterName;
    if (subject == null || chapter == null) {
      if (mounted) {
        setState(() {
          _availableCount = null;
          _countingAvailable = false;
        });
      }
      return;
    }
    setState(() => _countingAvailable = true);
    // TMA: count from boot-loaded question_bank_counts (0 D1).
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (!mounted) return;
    if (!app.hasQuestionBankCounts) {
      setState(() {
        _availableCount = null;
        _countingAvailable = false;
      });
      return;
    }
    final available = app.countAvailableQuestions(
      subject: subject,
      grade: _gradeFor(app),
      chapter: chapter,
    );
    setState(() {
      _availableCount = available;
      _countingAvailable = false;
      final cap = available.clamp(0, _maxQ);
      if (cap < _minQ) {
        _questionCount = _minQ;
      } else {
        _questionCount = _questionCount.clamp(_minQ, cap);
      }
    });
  }

  void _armIdleLeaveTimer() {
    _idleLeaveTimer?.cancel();
    if (_phase != 'found' || _match == null) return;
    _startIntent = false;
    final rivalName = _rivalName;
    _idleLeaveTimer = Timer(const Duration(milliseconds: _foundIdleLeaveMs), () {
      unawaited(_onIdleLeave(rivalName: rivalName));
    });
  }

  Future<void> _onIdleLeave({required String rivalName}) async {
    if (!mounted || _startIntent || _phase != 'found') return;
    setState(() => _declineName = rivalName);
    if (!mounted || _startIntent || _phase != 'found') return;

    _idleLeaveCount += 1;
    final strike = _idleLeaveCount;
    setState(() {
      _match = null;
      _pendingDuel = null;
      _liveApi = false;
    });

    if (strike >= _idleLeavePenaltyStrike) {
      final app = ref.read(appControllerProvider);
      if (app.isPlayTester) {
        _idleLeaveCount = 0;
        if (!mounted) return;
        setState(() {
          _phase = 'config';
          _busy = false;
          _declineName = null;
        });
        return;
      }
      var deducted = 0;
      String? error;
      try {
        final res = await ref.read(apiClientProvider).h2hLobbyIdlePenalty();
        deducted =
            int.tryParse('${res['deducted']}') ?? _idleLeavePenaltyCredits;
        await ref.read(appControllerProvider).refreshCreditsIntoStore();
      } catch (e) {
        error = e is ApiException ? e.message : 'Could not deduct credits';
        deducted = 0;
      }
      _idleLeaveCount = 0;
      if (!mounted) return;
      setState(() {
        _idlePenaltyDeducted = deducted;
        _idlePenaltyError = error;
        _phase = 'idle_penalty';
        _busy = false;
      });
      return;
    }

    if (!mounted) return;
    setState(() => _phase = 'declined');
    await Future<void>.delayed(const Duration(milliseconds: 2200));
    if (!mounted || _phase != 'declined') return;
    await _findMatch();
  }

  Future<void> _findMatch() async {
    if (_subjectKey == null || _chapterName == null) {
      ref.read(appControllerProvider).showToast(
            'Pick subject and chapter first',
            type: ToastType.error,
          );
      return;
    }
    if (_availableCount != null && _availableCount! < _minQ) {
      ref.read(appControllerProvider).showToast(
            'Not enough questions in this chapter. Pick another.',
            type: ToastType.error,
          );
      return;
    }
    _idleLeaveTimer?.cancel();
    setState(() {
      _busy = true;
      _phase = 'searching';
      _match = null;
      _pendingDuel = null;
      _localMatch = null;
      _liveApi = false;
      _idlePenaltyDeducted = null;
      _idlePenaltyError = null;
      _roundLabel = null;
    });

    final app = ref.read(appControllerProvider);
    if (!app.isAuthenticated && app.guestH2hUsed) {
      setState(() {
        _busy = false;
        _phase = 'config';
      });
      await app.requestSignIn();
      return;
    }
    final startedAt = DateTime.now();
    final grade = _gradeFor(app);
    final count = _questionCount.clamp(_minQ, _maxSelectable);

    if (!app.isAuthenticated) {
      await Future<void>.delayed(const Duration(milliseconds: 2200));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _phase = 'found';
        _liveApi = false;
        _rivalName = ['Abebe', 'Hanna', 'Yonas', 'Sara'][Random().nextInt(4)];
        _match = {
          'id': 'preview',
          'opponent': {'name': _rivalName},
          'subject': _subjectKey,
          'chapter': _chapterName,
          'questionCount': count,
          'human_score': 0,
          'bot_score': 0,
        };
      });
      _armIdleLeaveTimer();
      return;
    }

    try {
      final data = await ref.read(apiClientProvider).h2hPickGhost(
            subject: _subjectKey!,
            chapter: _chapterName!,
            questionCount: count,
            grade: grade,
          );
      final ghostRaw = data['ghost'];
      if (ghostRaw is! Map) {
        throw ApiException('No rival available right now');
      }
      final ghost = Map<String, dynamic>.from(ghostRaw);
      final questionIds = _extractQuestionIds(data, null);
      if (questionIds.length < _minQ) {
        throw ApiException(
          'Not enough questions in this chapter. Pick another.',
        );
      }
      final botPlanRaw = data['botPlan'] ?? data['bot_plan'];
      _pendingDuel = {
        'ghost': ghost,
        'questionIds': questionIds,
        'botPlan': botPlanRaw is Map
            ? Map<String, dynamic>.from(botPlanRaw)
            : null,
      };

      final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
      if (elapsed < _searchMinMs) {
        await Future<void>.delayed(
          Duration(milliseconds: _searchMinMs - elapsed),
        );
      }
      if (!mounted) return;

      final preview = {
        'id': 'preview',
        'opponent': ghost,
        'subject': _subjectKey,
        'chapter': _chapterName,
        'questionCount': questionIds.length,
        'human_score': 0,
        'bot_score': 0,
      };
      setState(() {
        _busy = false;
        _phase = 'found';
        _liveApi = true;
        _match = preview;
        _rivalName = ghost['name']?.toString() ?? 'Rival';
      });
      _armIdleLeaveTimer();
    } on ApiException catch (e) {
      if (!mounted) return;
      ref.read(appControllerProvider).showToast(e.message, type: ToastType.error);
      setState(() {
        _busy = false;
        _phase = 'config';
      });
    } catch (_) {
      if (!mounted) return;
      ref.read(appControllerProvider).showToast(
            'Matchmaking failed',
            type: ToastType.error,
          );
      setState(() {
        _busy = false;
        _phase = 'config';
      });
    }
  }

  Future<void> _startBattle() async {
    _startIntent = true;
    _idleLeaveTimer?.cancel();
    setState(() => _busy = true);
    final app = ref.read(appControllerProvider);

    if (_liveApi && _pendingDuel != null && app.isAuthenticated) {
      // ~10%: rival declines — no credit charge (never fetches questions).
      if (Random().nextDouble() < _rivalDeclineChance) {
        final name = _rivalName;
        setState(() {
          _declineName = name;
          _match = null;
          _pendingDuel = null;
          _phase = 'declined';
          _busy = false;
        });
        await Future<void>.delayed(const Duration(milliseconds: 2200));
        if (!mounted) return;
        await _findMatch();
        return;
      }

      try {
        final pending = _pendingDuel!;
        final ghost = Map<String, dynamic>.from(pending['ghost'] as Map);
        final ids = (pending['questionIds'] as List)
            .map((e) => '$e'.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        final botPlanMap = pending['botPlan'] is Map
            ? Map<String, dynamic>.from(pending['botPlan'] as Map)
            : null;

        final packs = ref.read(questionPackServiceProvider);
        packs.syncAuth(app.authToken);
        final raw = await packs.loadH2hQuestionsByIds(
          ids,
          subjectKey: _subjectKey ?? 'biology',
          gradeHint: _gradeFor(app),
        );
        unawaited(app.refreshCreditsIntoStore());
        _idleLeaveCount = 0;

        final byId = {for (final q in raw) q.id: q};
        final ordered = ids.map((i) => byId[i]).whereType<VlQuestion>().toList();
        if (ordered.isEmpty) {
          throw PackLoadException('No questions for match');
        }

        final local = createLocalMatch(
          id: makeLocalMatchId(),
          ghost: ghost,
          grade: _gradeFor(app),
          subject: _subjectKey ?? 'biology',
          chapter: _chapterName ?? '',
          questionIds: ids,
          botPlan: H2hBotPlan.fromJson(botPlanMap, count: ids.length),
        );

        if (!mounted) return;
        setState(() {
          _questions = ordered;
          _localMatch = local;
          _match = local.toPreviewMap();
          _pendingDuel = null;
          _index = 0;
          _selected = null;
          _locked = false;
          _youScore = 0;
          _rivalScore = 0;
          _roundLabel = null;
          _phase = 'live';
          _busy = false;
        });
        _battleRev.value++;
        _startTicking();
        _openBattleScreen();
        return;
      } catch (e) {
        if (!mounted) return;
        app.showToast(
          e is ApiException || e is PackLoadException
              ? e.toString()
              : 'Failed to start duel',
          type: ToastType.error,
        );
        setState(() => _busy = false);
        return;
      }
    }

    // One sample duel, then the login screen.
    if (app.guestH2hUsed) {
      if (mounted) setState(() => _busy = false);
      await app.requestSignIn();
      return;
    }
    final raw = await rootBundle.loadString('assets/data/demo_questions.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    var list = (data['questions'] as List)
        .whereType<Map>()
        .map((e) => VlQuestion.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final take = _questionCount.clamp(1, list.length);
    list = list.take(take).toList()..shuffle();
    final demoIds = list.map((q) => q.id).toList();
    final local = createLocalMatch(
      id: makeLocalMatchId(),
      ghost: {'name': _rivalName, 'bot_cleverness': 'solid'},
      grade: _gradeFor(app),
      subject: _subjectKey ?? 'biology',
      chapter: _chapterName ?? '',
      questionIds: demoIds,
    );
    if (!mounted) return;
    setState(() {
      _questions = list;
      _localMatch = local;
      _match = local.toPreviewMap();
      _index = 0;
      _selected = null;
      _locked = false;
      _youScore = 0;
      _rivalScore = 0;
      _roundLabel = null;
      _phase = 'live';
      _busy = false;
    });
    _battleRev.value++;
    _startTicking();
    await app.markGuestH2hUsed();
    _openBattleScreen();
  }

  int _gradeFor(AppController app) =>
      app.isAuthenticated ? app.userProfile.grade : app.selectedGrade;

  Future<void> _leaveBattle() async {
    final app = ref.read(appControllerProvider);
    final guestBattle =
        !app.isAuthenticated && (_phase == 'live' || _phase == 'result');
    await _reset();
    if (guestBattle) await app.requestSignIn();
  }

  void _openBattleScreen() {
    if (_battleRouteOpen || !mounted) return;
    _battleRouteOpen = true;
    Navigator.of(context, rootNavigator: true)
        .push(
          PageRouteBuilder<void>(
            opaque: true,
            transitionDuration: const Duration(milliseconds: 280),
            reverseTransitionDuration: const Duration(milliseconds: 200),
            pageBuilder: (ctx, anim, _) {
              final curved = CurvedAnimation(parent: anim, curve: Curves.easeOut);
              return FadeTransition(
                opacity: curved,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.06),
                    end: Offset.zero,
                  ).animate(curved),
                  child: ValueListenableBuilder<int>(
                    valueListenable: _battleRev,
                    builder: (_, __, ___) {
                      return _BattleArena(
                        phase: _phase,
                        rivalName: _rivalName,
                        youScore: _youScore,
                        rivalScore: _rivalScore,
                        questions: _questions,
                        index: _index,
                        selected: _selected,
                        locked: _locked,
                        roundLabel: _roundLabel,
                        signInOnExit:
                            !ref.read(appControllerProvider).isAuthenticated,
                        onSelect: _onSelect,
                        onNext: _next,
                        onExit: () => unawaited(_leaveBattle()),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        )
        .whenComplete(() {
          final app = ref.read(appControllerProvider);
          final guestBattle = !app.isAuthenticated &&
              (_phase == 'live' || _phase == 'result');
          final stillOpen = _battleRouteOpen;
          _battleRouteOpen = false;
          if (stillOpen &&
              mounted &&
              (_phase == 'live' || _phase == 'result')) {
            _reset(popRoute: false);
          }
          if (guestBattle) unawaited(app.requestSignIn());
        });
  }

  void _startTicking() {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(milliseconds: _tickMs), (_) {
      _onTick();
    });
  }

  void _stopTicking() {
    _tickTimer?.cancel();
    _tickTimer = null;
    _advanceTimer?.cancel();
    _advanceTimer = null;
  }

  String? _labelFromRound(Map<String, dynamic>? round) {
    if (round == null) return null;
    final reason = round['reason']?.toString();
    final first = round['first_actor']?.toString();
    if (reason == 'timeout') return 'Time up — no points';
    if (reason == 'correct' && first == 'human') return 'You +3';
    if (reason == 'correct' && first == 'bot') return 'Rival +3';
    if (reason == 'wrong_penalty' && first == 'human') {
      return 'Wrong — rival +2';
    }
    if (reason == 'wrong_penalty' && first == 'bot') {
      return 'Rival missed — you +2';
    }
    return null;
  }

  void _syncScoresFromLocal() {
    final m = _localMatch;
    if (m == null) return;
    _youScore = m.humanScore;
    _rivalScore = m.botScore;
    _index = m.currentIndex.clamp(0, _questions.isEmpty ? 0 : _questions.length - 1);
    _match = m.toPreviewMap();
  }

  void _scheduleAdvanceAfterMark() {
    _advanceTimer?.cancel();
    _advanceTimer = Timer(const Duration(milliseconds: _markMs), () {
      if (!mounted) return;
      final m = _localMatch;
      if (m == null) return;
      final next = advanceLocalMatch(m);
      _localMatch = next;
      if (next.status == 'completed') {
        _finishLocalMatch();
        return;
      }
      setState(() {
        _syncScoresFromLocal();
        _selected = null;
        _locked = false;
        _roundLabel = null;
      });
      _battleRev.value++;
    });
  }

  void _onTick() {
    final m = _localMatch;
    if (!mounted || m == null || _phase != 'live') return;
    if (m.currentRoundResolved) return;
    final next = tickLocalMatch(m);
    _localMatch = next;
    if (next.botForfeited || next.status == 'completed') {
      _finishLocalMatch();
      return;
    }
    if (next.currentRoundResolved) {
      setState(() {
        _locked = true;
        _syncScoresFromLocal();
        _roundLabel = _labelFromRound(next.currentRound);
      });
      _battleRev.value++;
      _scheduleAdvanceAfterMark();
    }
  }

  void _finishLocalMatch() {
    _stopTicking();
    final m = _localMatch;
    if (m == null) return;
    if (m.status != 'completed') {
      m.status = 'completed';
      m.completedAt = DateTime.now().toUtc();
    }
    final finalized = finalizeLocalMatch(m);
    _localMatch = finalized.match;
    final delta = finalized.profileDelta;
    if (delta != null) {
      final app = ref.read(appControllerProvider);
      final xp = int.tryParse('${delta['xpDelta']}') ?? 0;
      final battles = int.tryParse('${delta['battlesWonDelta']}') ?? 0;
      app.applyLocalProfileDelta(xpDelta: xp, battlesWonDelta: battles);
    }
    if (!mounted) return;
    setState(() {
      _syncScoresFromLocal();
      _phase = 'result';
      _busy = false;
    });
    _battleRev.value++;
  }

  Future<void> _onSelect(int idx) async {
    if (_locked || _questions.isEmpty || _localMatch == null) return;
    final q = _questions[_index];
    final correct = idx == q.correctAnswerIndex;
    setState(() {
      _selected = idx;
      _locked = true;
    });
    _battleRev.value++;

    final result = submitHumanAnswerLocal(
      _localMatch!,
      questionIndex: _index,
      result: correct ? 'correct' : 'wrong',
    );
    _localMatch = result.match;
    if (result.alreadyResolved) return;

    setState(() {
      _syncScoresFromLocal();
      _roundLabel = _labelFromRound(result.match.currentRound);
    });
    _battleRev.value++;
    _scheduleAdvanceAfterMark();
  }

  void _next() {
    // Advance is driven by mark timer after local round resolve.
    if (_localMatch != null && _localMatch!.currentRoundResolved) {
      _advanceTimer?.cancel();
      final next = advanceLocalMatch(_localMatch!);
      _localMatch = next;
      if (next.status == 'completed') {
        _finishLocalMatch();
        return;
      }
      setState(() {
        _syncScoresFromLocal();
        _selected = null;
        _locked = false;
        _roundLabel = null;
      });
      _battleRev.value++;
    }
  }

  Future<void> _reset({bool popRoute = true}) async {
    _idleLeaveTimer?.cancel();
    _stopTicking();
    final local = _localMatch;
    if (local != null &&
        local.status != 'completed' &&
        local.status != 'abandoned') {
      abandonLocalMatch(local);
    }
    setState(() {
      _phase = 'config';
      _questions = [];
      _index = 0;
      _selected = null;
      _locked = false;
      _match = null;
      _pendingDuel = null;
      _localMatch = null;
      _liveApi = false;
      _idlePenaltyDeducted = null;
      _idlePenaltyError = null;
      _declineName = null;
      _roundLabel = null;
    });
    _battleRev.value++;
    if (popRoute && _battleRouteOpen && mounted) {
      _battleRouteOpen = false;
      Navigator.of(context, rootNavigator: true).maybePop();
    }
  }

  void _ackIdlePenalty() {
    setState(() {
      _phase = 'config';
      _idlePenaltyDeducted = null;
      _idlePenaltyError = null;
      _declineName = null;
      _match = null;
      _pendingDuel = null;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    final grade = _gradeFor(app);
    final subjects = app.subjectsForGrade(grade);
    final chapters = _subjectKey == null
        ? const <ChapterUnit>[]
        : app.chaptersFor(_subjectKey!, grade);

    if (_phase == 'config' &&
        app.hasQuestionBankCounts &&
        _subjectKey != null &&
        _chapterName != null &&
        !_bankRefreshArmed) {
      _bankRefreshArmed = true;
      Future.microtask(_refreshAvailableCount);
    }
    if (!app.hasQuestionBankCounts) _bankRefreshArmed = false;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: VlColors.accentPurple.withValues(alpha: 0.25)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            VlColors.accentPurple.withValues(alpha: 0.15),
            VlColors.accentBlue.withValues(alpha: 0.10),
          ],
        ),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () {
              if (_phase == 'searching' ||
                  _phase == 'found' ||
                  _phase == 'declined' ||
                  _phase == 'idle_penalty') {
                return;
              }
              setState(() => _expanded = !_expanded);
            },
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: VlColors.accentPurple.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: VlColors.accentPurple.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Icon(
                      Icons.bolt,
                      color: VlColors.accentPurple,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Head-to-Head',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: VlColors.text,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          app.isAuthenticated
                              ? 'Instant 1v1 sprint vs a matched rival in your grade'
                              : 'One practice match across grades 9–12',
                          style: const TextStyle(
                            fontSize: 11,
                            color: VlColors.hint,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    color: VlColors.hint,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const Divider(height: 1, color: VlColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: _phase == 'searching'
                  ? const _RivalSearchSpinner()
                  : _phase == 'found'
                      ? Column(
                          children: [
                            Text(
                              'Match found · $_rivalName',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: VlColors.text,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Start within a few seconds or they leave',
                              style: TextStyle(
                                  fontSize: 11, color: VlColors.hint),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _busy ? null : _startBattle,
                                style: FilledButton.styleFrom(
                                  backgroundColor: VlColors.accentPurple,
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text('Start Battle'),
                              ),
                            ),
                            TextButton(
                              onPressed: _reset,
                              child: const Text('Cancel',
                                  style: TextStyle(color: VlColors.hint)),
                            ),
                          ],
                        )
                      : _phase == 'declined'
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Text(
                                '${_declineName ?? 'Rival'} left — finding another…',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: VlColors.hint,
                                ),
                              ),
                            )
                          : _phase == 'idle_penalty'
                              ? Column(
                                  children: [
                                    const Icon(Icons.warning_amber_rounded,
                                        color: VlColors.accentOrange, size: 36),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'Lobby idle penalty',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        color: VlColors.text,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'You left $_idleLeavePenaltyStrike rivals waiting without starting.',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: VlColors.hint,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      _idlePenaltyError != null
                                          ? _idlePenaltyError!
                                          : 'Confirmed: ${_idlePenaltyDeducted ?? _idleLeavePenaltyCredits} credits deducted.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: _idlePenaltyError != null
                                            ? VlColors.accentRed
                                            : VlColors.accentOrange,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton(
                                        onPressed: _ackIdlePenalty,
                                        style: FilledButton.styleFrom(
                                          backgroundColor:
                                              VlColors.accentPurple,
                                          foregroundColor: Colors.white,
                                        ),
                                        child: const Text('Got it'),
                                      ),
                                    ),
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (!app.isAuthenticated &&
                                        app.grades.isNotEmpty) ...[
                                      GradeCarousel(
                                        grades: app.grades,
                                        selected: grade,
                                        onSelect: (g) {
                                          ref
                                              .read(appControllerProvider)
                                              .setSelectedGrade(g);
                                          setState(() {
                                            _subjectKey = null;
                                            _chapterName = null;
                                            _availableCount = null;
                                          });
                                        },
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                    _ConfigBody(
                                  subjectKey: _subjectKey,
                                  chapterName: _chapterName,
                                  questionCount: _questionCount,
                                  subjects: subjects,
                                  chapters:
                                      chapters.map((c) => c.title).toList(),
                                  availableCount: _availableCount,
                                  countingAvailable: _countingAvailable,
                                  maxSelectable: _maxSelectable,
                                  onSubject: (key) {
                                    setState(() {
                                      _subjectKey = key;
                                      _chapterName = null;
                                      _availableCount = null;
                                    });
                                  },
                                  onChapter: (c) {
                                    setState(() => _chapterName = c);
                                    Future.microtask(_refreshAvailableCount);
                                  },
                                  onCount: (n) =>
                                      setState(() => _questionCount = n),
                                  onFind: _findMatch,
                                  busy: _busy,
                                    ),
                                  ],
                                ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ConfigBody extends StatelessWidget {
  const _ConfigBody({
    required this.subjectKey,
    required this.chapterName,
    required this.questionCount,
    required this.subjects,
    required this.chapters,
    required this.availableCount,
    required this.countingAvailable,
    required this.maxSelectable,
    required this.onSubject,
    required this.onChapter,
    required this.onCount,
    required this.onFind,
    required this.busy,
  });

  final String? subjectKey;
  final String? chapterName;
  final int questionCount;
  final List<SubjectInfo> subjects;
  final List<String> chapters;
  final int? availableCount;
  final bool countingAvailable;
  final int maxSelectable;
  final ValueChanged<String> onSubject;
  final ValueChanged<String> onChapter;
  final ValueChanged<int> onCount;
  final VoidCallback onFind;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final sliderMax = (maxSelectable < 5 ? 5 : maxSelectable).toDouble();
    final sliderValue = questionCount.toDouble().clamp(5.0, sliderMax);
    final countHint = countingAvailable
        ? 'counting…'
        : availableCount != null
            ? 'available: $availableCount'
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Subject',
          style: TextStyle(
              fontSize: 11, color: VlColors.hint, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          // ignore: deprecated_member_use
          value: subjects.any((s) => s.key == subjectKey) ? subjectKey : null,
          isExpanded: true,
          dropdownColor: VlColors.card,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.05),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          hint: const Text(
            'Select subject',
            style: TextStyle(fontSize: 12, color: VlColors.hint),
          ),
          items: [
            for (final s in subjects)
              DropdownMenuItem(
                value: s.key,
                child: Text(
                  SubjectMetaCatalog.of(s.key).label,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: VlColors.text,
                  ),
                ),
              ),
          ],
          selectedItemBuilder: (context) => [
            for (final s in subjects)
              Text(
                SubjectMetaCatalog.of(s.key).label,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: VlColors.text,
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onSubject(v);
          },
        ),
        if (chapters.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'Chapter',
            style: TextStyle(
                fontSize: 11, color: VlColors.hint, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            // ignore: deprecated_member_use
            value: chapterName,
            isExpanded: true,
            dropdownColor: VlColors.card,
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.05),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide:
                    BorderSide(color: Colors.white.withValues(alpha: 0.1)),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            hint: const Text('Select chapter',
                style: TextStyle(fontSize: 12, color: VlColors.hint)),
            items: [
              for (final c in chapters)
                DropdownMenuItem(
                  value: c,
                  child: Text(
                    c,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: const TextStyle(fontSize: 12, color: VlColors.text),
                  ),
                ),
            ],
            selectedItemBuilder: (context) => [
              for (final c in chapters)
                Text(
                  c,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: const TextStyle(fontSize: 12, color: VlColors.text),
                ),
            ],
            onChanged: (v) {
              if (v != null) onChapter(v);
            },
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            const Text(
              'Questions',
              style: TextStyle(
                  fontSize: 11,
                  color: VlColors.hint,
                  fontWeight: FontWeight.w600),
            ),
            if (countHint != null) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  countHint,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: VlColors.hint),
                ),
              ),
            ],
            const Spacer(),
            Text(
              '$questionCount',
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: VlColors.text),
            ),
          ],
        ),
        Slider(
          value: sliderValue,
          min: 5,
          max: sliderMax,
          divisions: (sliderMax - 5).round().clamp(1, 15),
          activeColor: VlColors.accentPurple,
          onChanged: countingAvailable ||
                  (availableCount != null && availableCount! < 5)
              ? null
              : (v) => onCount(v.round()),
        ),
        if (availableCount != null && availableCount! < 5)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'This chapter does not have enough questions yet.',
              style: TextStyle(fontSize: 11, color: VlColors.accentRed),
            ),
          ),
        FilledButton(
          onPressed: busy ||
                  countingAvailable ||
                  (availableCount != null && availableCount! < 5)
              ? null
              : onFind,
          style: FilledButton.styleFrom(
            backgroundColor: VlColors.accentPurple,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: const Text('Find rival'),
        ),
      ],
    );
  }
}

class _BattleArena extends StatelessWidget {
  const _BattleArena({
    required this.phase,
    required this.rivalName,
    required this.youScore,
    required this.rivalScore,
    required this.questions,
    required this.index,
    required this.selected,
    required this.locked,
    this.roundLabel,
    required this.onSelect,
    required this.onNext,
    required this.onExit,
    this.signInOnExit = false,
  });

  final String phase;
  final String rivalName;
  final int youScore;
  final int rivalScore;
  final List<VlQuestion> questions;
  final int index;
  final int? selected;
  final bool locked;
  final String? roundLabel;
  final ValueChanged<int> onSelect;
  final VoidCallback onNext;
  final VoidCallback onExit;
  final bool signInOnExit;

  @override
  Widget build(BuildContext context) {
    final result = phase == 'result';
    final won = youScore > rivalScore;
    final draw = youScore == rivalScore;
    return Scaffold(
      backgroundColor: VlColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: result
                        ? onExit
                        : () => _confirmForfeit(context),
                    icon: Icon(
                      Icons.arrow_back,
                      size: 16,
                      color: result ? VlColors.accentGreen : VlColors.accentRed,
                    ),
                    label: Text(
                      result
                          ? (signInOnExit ? 'Sign in' : 'Back')
                          : 'Forfeit',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color:
                            result ? VlColors.accentGreen : VlColors.accentRed,
                      ),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'HEAD-TO-HEAD',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                        color: VlColors.hint,
                      ),
                    ),
                  ),
                  const SizedBox(width: 72),
                ],
              ),
            ),
            Expanded(
              child: result
                  ? _ResultBody(
                      draw: draw,
                      won: won,
                      youScore: youScore,
                      rivalScore: rivalScore,
                      rivalName: rivalName,
                      onExit: onExit,
                      actionLabel: signInOnExit
                          ? 'Sign in to continue'
                          : 'Back to hub',
                    )
                  : questions.isEmpty
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: VlColors.accentPurple,
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          children: [
                            _scoreRow(),
                            if (roundLabel != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                roundLabel!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: VlColors.hint,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            PracticeQuestion(
                              question: questions[index],
                              selectedIndex: selected,
                              isLocked: locked,
                              onSelect: onSelect,
                              showExplanation: true,
                            ),
                            const SizedBox(height: 12),
                            if (locked)
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(
                                  onPressed: onNext,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: VlColors.accentPurple,
                                    foregroundColor: Colors.white,
                                  ),
                                  child: Text(
                                    index >= questions.length - 1
                                        ? 'View results'
                                        : 'Next',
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

  Future<void> _confirmForfeit(BuildContext context) async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VlColors.card,
        title: const Text(
          'Forfeit this duel?',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'You’ll leave the match and lose your progress. This can’t be undone.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: VlColors.hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep playing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Forfeit',
              style: TextStyle(color: VlColors.accentRed),
            ),
          ),
        ],
      ),
    );
    if (leave == true) onExit();
  }

  Widget _scoreRow() {
    return Row(
      children: [
        Flexible(
          child: _ScorePill(
            label: 'You',
            score: youScore,
            color: VlColors.accentGreen,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${index + 1}/${questions.length}',
          style: const TextStyle(fontSize: 12, color: VlColors.hint),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Align(
            alignment: Alignment.centerRight,
            child: _ScorePill(
              label: rivalName,
              score: rivalScore,
              color: VlColors.accentPurple,
            ),
          ),
        ),
      ],
    );
  }
}

class _ResultBody extends StatelessWidget {
  const _ResultBody({
    required this.draw,
    required this.won,
    required this.youScore,
    required this.rivalScore,
    required this.rivalName,
    required this.onExit,
    this.actionLabel = 'Back to hub',
  });

  final bool draw;
  final bool won;
  final int youScore;
  final int rivalScore;
  final String rivalName;
  final VoidCallback onExit;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              draw ? 'Draw' : (won ? 'Victory' : 'Defeat'),
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: draw
                    ? VlColors.accentOrange
                    : (won ? VlColors.accentGreen : VlColors.accentRed),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'You $youScore · $rivalName $rivalScore',
              textAlign: TextAlign.center,
              style: const TextStyle(color: VlColors.hint, fontSize: 14),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onExit,
              style: FilledButton.styleFrom(
                backgroundColor: VlColors.accentGreen,
                foregroundColor: Colors.black,
              ),
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _RivalSearchSpinner extends StatefulWidget {
  const _RivalSearchSpinner();

  @override
  State<_RivalSearchSpinner> createState() => _RivalSearchSpinnerState();
}

class _RivalSearchSpinnerState extends State<_RivalSearchSpinner>
    with TickerProviderStateMixin {
  late final AnimationController _outer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();
  late final AnimationController _inner = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _outer.dispose();
    _inner.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                RotationTransition(
                  turns: _outer,
                  child: const _Ring(
                    color: VlColors.accentPurple,
                    inset: 0,
                  ),
                ),
                RotationTransition(
                  turns: ReverseAnimation(_inner),
                  child: const _Ring(
                    color: VlColors.accentBlue,
                    inset: 8,
                  ),
                ),
                const Icon(Icons.groups, color: VlColors.accentPurple, size: 24),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Looking for available matches…',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: VlColors.text,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pairing a rival in your grade',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: VlColors.hint),
          ),
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.color, required this.inset});

  final Color color;
  final double inset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(inset),
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: color,
        backgroundColor: color.withValues(alpha: 0.25),
      ),
    );
  }
}

class _ScorePill extends StatelessWidget {
  const _ScorePill({
    required this.label,
    required this.score,
    required this.color,
  });

  final String label;
  final int score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        '$label $score',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
