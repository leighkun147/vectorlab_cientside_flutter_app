import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../data/question_pack_service.dart';
import '../../data/subject_meta.dart';
import '../../models/question.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';
import '../study/widgets/practice_question.dart';

/// Mirrors TMA `HeadToHeadHub` — config → search → found → live (API + demo fallback).
class HeadToHeadHub extends ConsumerStatefulWidget {
  const HeadToHeadHub({super.key, this.defaultExpanded = true});

  final bool defaultExpanded;

  @override
  ConsumerState<HeadToHeadHub> createState() => _HeadToHeadHubState();
}

class _HeadToHeadHubState extends ConsumerState<HeadToHeadHub> {
  late bool _expanded;
  String _phase = 'config';
  String? _subjectKey;
  String? _chapterName;
  int _questionCount = 10;
  bool _busy = false;
  List<VlQuestion> _questions = [];
  int _index = 0;
  int? _selected;
  bool _locked = false;
  int _youScore = 0;
  int _rivalScore = 0;
  String _rivalName = 'Rival';
  Map<String, dynamic>? _match;
  bool _liveApi = false;

  @override
  void initState() {
    super.initState();
    _expanded = widget.defaultExpanded;
  }

  Future<void> _findMatch() async {
    if (_subjectKey == null || _chapterName == null) {
      ref.read(appControllerProvider).showToast(
            'Pick subject and chapter first',
            type: ToastType.error,
          );
      return;
    }
    setState(() {
      _busy = true;
      _phase = 'searching';
      _match = null;
      _liveApi = false;
    });

    final app = ref.read(appControllerProvider);
    final startedAt = DateTime.now();

    if (app.isAuthenticated) {
      try {
        final data = await ref.read(apiClientProvider).h2hMatchmake(
              subject: _subjectKey!,
              chapter: _chapterName!,
              questionCount: _questionCount,
            );
        final match = data['match'];
        final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
        if (elapsed < 1800) {
          await Future<void>.delayed(Duration(milliseconds: 1800 - elapsed));
        }
        if (!mounted) return;
        final opponent = match is Map ? match['opponent'] : null;
        setState(() {
          _busy = false;
          _phase = 'found';
          _liveApi = true;
          _match = match is Map ? Map<String, dynamic>.from(match) : null;
          _rivalName = (opponent is Map
                  ? opponent['name']
                  : null)
              ?.toString() ??
              'Rival';
        });
        return;
      } on ApiException catch (e) {
        if (!mounted) return;
        ref.read(appControllerProvider).showToast(e.message, type: ToastType.error);
        setState(() {
          _busy = false;
          _phase = 'config';
        });
        return;
      } catch (e) {
        if (!mounted) return;
        ref.read(appControllerProvider).showToast(
              'Matchmaking failed',
              type: ToastType.error,
            );
        setState(() {
          _busy = false;
          _phase = 'config';
        });
        return;
      }
    }

    await Future<void>.delayed(const Duration(milliseconds: 2200));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _phase = 'found';
      _liveApi = false;
      _rivalName = ['Abebe', 'Hanna', 'Yonas', 'Sara'][Random().nextInt(4)];
    });
  }

  Future<void> _startBattle() async {
    setState(() => _busy = true);
    final app = ref.read(appControllerProvider);

    if (_liveApi && _match != null && app.isAuthenticated) {
      try {
        final id = _match!['id']?.toString() ?? '';
        final started = await ref.read(apiClientProvider).h2hStart(id);
        final match = started['match'];
        if (match is Map) {
          _match = Map<String, dynamic>.from(match);
        }
        final packs = ref.read(questionPackServiceProvider);
        packs.authToken = app.authToken;
        final raw = await packs.loadH2hPack(id);
        final ids = (_match?['question_ids'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [];
        final byId = {for (final q in raw) q.id: q};
        final ordered = ids.isNotEmpty
            ? ids.map((i) => byId[i]).whereType<VlQuestion>().toList()
            : raw;
        if (ordered.isEmpty) throw PackLoadException('No questions for match');
        if (!mounted) return;
        setState(() {
          _questions = ordered;
          _index = int.tryParse('${_match?['current_index']}') ?? 0;
          _selected = null;
          _locked = false;
          _youScore = int.tryParse('${_match?['human_score']}') ?? 0;
          _rivalScore = int.tryParse('${_match?['bot_score']}') ?? 0;
          _phase = 'live';
          _busy = false;
        });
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

    final raw = await rootBundle.loadString('assets/data/demo_questions.json');
    final data = jsonDecode(raw) as Map<String, dynamic>;
    var list = (data['questions'] as List)
        .whereType<Map>()
        .map((e) => VlQuestion.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final take = _questionCount.clamp(1, list.length);
    list = list.take(take).toList()..shuffle();
    if (!mounted) return;
    setState(() {
      _questions = list;
      _index = 0;
      _selected = null;
      _locked = false;
      _youScore = 0;
      _rivalScore = 0;
      _phase = 'live';
      _busy = false;
    });
  }

  Future<void> _onSelect(int idx) async {
    if (_locked || _questions.isEmpty) return;
    final q = _questions[_index];
    final correct = idx == q.correctAnswerIndex;
    setState(() {
      _selected = idx;
      _locked = true;
    });

    if (_liveApi && _match != null) {
      try {
        final data = await ref.read(apiClientProvider).h2hAnswer(
              _match!['id'].toString(),
              questionIndex: _index,
              result: correct ? 'correct' : 'wrong',
            );
        final match = data['match'];
        if (match is Map && mounted) {
          setState(() {
            _match = Map<String, dynamic>.from(match);
            _youScore = int.tryParse('${match['human_score']}') ?? _youScore;
            _rivalScore = int.tryParse('${match['bot_score']}') ?? _rivalScore;
          });
        }
        ref.read(appControllerProvider).showToast(
              correct ? 'Round locked' : 'Wrong',
              type: correct ? ToastType.success : ToastType.error,
            );
      } on ApiException catch (e) {
        ref.read(appControllerProvider).showToast(e.message, type: ToastType.error);
        if (mounted) setState(() => _locked = false);
      }
      return;
    }

    setState(() {
      if (correct) {
        _youScore += 3;
      } else {
        _rivalScore += 2;
      }
    });
    ref.read(appControllerProvider).showToast(
          correct ? 'You +3' : 'Wrong — rival +2',
          type: correct ? ToastType.success : ToastType.error,
        );
  }

  void _next() {
    if (_liveApi && _match != null) {
      final status = _match!['status']?.toString();
      final serverIdx = int.tryParse('${_match!['current_index']}') ?? (_index + 1);
      if (status == 'completed' || serverIdx >= _questions.length) {
        setState(() => _phase = 'result');
        return;
      }
      setState(() {
        _index = serverIdx.clamp(0, _questions.length - 1);
        _selected = null;
        _locked = false;
      });
      return;
    }

    if (_index >= _questions.length - 1) {
      setState(() => _phase = 'result');
      return;
    }
    setState(() {
      _index += 1;
      _selected = null;
      _locked = false;
    });
  }

  Future<void> _reset() async {
    final id = _match?['id']?.toString();
    if (_liveApi && id != null && id.isNotEmpty) {
      try {
        await ref.read(apiClientProvider).h2hAbandon(id);
      } catch (_) {}
    }
    setState(() {
      _phase = 'config';
      _questions = [];
      _index = 0;
      _selected = null;
      _locked = false;
      _match = null;
      _liveApi = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    final grade = app.userProfile.grade;
    final subjects = app.subjectsForGrade(grade);
    final chapters = _subjectKey == null
        ? const <ChapterUnit>[]
        : app.chaptersFor(_subjectKey!, grade);

    if (_phase == 'live' || _phase == 'result') {
      return _BattleArena(
        phase: _phase,
        rivalName: _rivalName,
        youScore: _youScore,
        rivalScore: _rivalScore,
        questions: _questions,
        index: _index,
        selected: _selected,
        locked: _locked,
        onSelect: _onSelect,
        onNext: _next,
        onExit: _reset,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: VlColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: VlColors.accentPurple.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: VlColors.accentPurple.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Icon(Icons.bolt, color: VlColors.accentPurple),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Head-to-Head',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: VlColors.text,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Instant duel vs a rival · first correct wins the round',
                          style: TextStyle(fontSize: 11, color: VlColors.hint),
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
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Column(
                        children: [
                          CircularProgressIndicator(
                              color: VlColors.accentPurple),
                          SizedBox(height: 12),
                          Text(
                            'Finding a rival…',
                            style:
                                TextStyle(color: VlColors.hint, fontSize: 13),
                          ),
                        ],
                      ),
                    )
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
                      : _ConfigBody(
                          subjectKey: _subjectKey,
                          chapterName: _chapterName,
                          questionCount: _questionCount,
                          subjects: subjects,
                          chapters: chapters.map((c) => c.title).toList(),
                          onSubject: (key) => setState(() {
                            _subjectKey = key;
                            _chapterName = null;
                          }),
                          onChapter: (c) => setState(() => _chapterName = c),
                          onCount: (n) => setState(() => _questionCount = n),
                          onFind: _findMatch,
                          busy: _busy,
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
  final ValueChanged<String> onSubject;
  final ValueChanged<String> onChapter;
  final ValueChanged<int> onCount;
  final VoidCallback onFind;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Subject',
          style: TextStyle(
              fontSize: 11, color: VlColors.hint, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in subjects)
              ChoiceChip(
                label: Text(SubjectMetaCatalog.of(s.key).label),
                selected: subjectKey == s.key,
                onSelected: (_) => onSubject(s.key),
                selectedColor: VlColors.accentPurple.withValues(alpha: 0.25),
                labelStyle: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: subjectKey == s.key
                      ? VlColors.accentPurple
                      : VlColors.text,
                ),
                backgroundColor: Colors.white.withValues(alpha: 0.05),
                side: BorderSide(
                  color: subjectKey == s.key
                      ? VlColors.accentPurple
                      : Colors.white.withValues(alpha: 0.1),
                ),
              ),
          ],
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
            value: chapterName,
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
                    style: const TextStyle(fontSize: 12, color: VlColors.text),
                  ),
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
          value: questionCount.toDouble().clamp(5, 20),
          min: 5,
          max: 20,
          divisions: 15,
          activeColor: VlColors.accentPurple,
          onChanged: (v) => onCount(v.round()),
        ),
        FilledButton(
          onPressed: busy ? null : onFind,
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
    required this.onSelect,
    required this.onNext,
    required this.onExit,
  });

  final String phase;
  final String rivalName;
  final int youScore;
  final int rivalScore;
  final List<VlQuestion> questions;
  final int index;
  final int? selected;
  final bool locked;
  final ValueChanged<int> onSelect;
  final VoidCallback onNext;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    if (phase == 'result') {
      final won = youScore >= rivalScore;
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: VlColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: VlColors.border),
        ),
        child: Column(
          children: [
            Text(
              won ? 'Victory' : 'Defeat',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: won ? VlColors.accentGreen : VlColors.accentRed,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'You $youScore · $rivalName $rivalScore',
              style: const TextStyle(color: VlColors.hint, fontSize: 13),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onExit,
              style: FilledButton.styleFrom(
                backgroundColor: VlColors.accentGreen,
                foregroundColor: Colors.black,
              ),
              child: const Text('Back to hub'),
            ),
          ],
        ),
      );
    }

    final q = questions[index];
    return Column(
      children: [
        Row(
          children: [
            _ScorePill(
                label: 'You', score: youScore, color: VlColors.accentGreen),
            const Spacer(),
            Text(
              '${index + 1}/${questions.length}',
              style: const TextStyle(fontSize: 12, color: VlColors.hint),
            ),
            const Spacer(),
            _ScorePill(
                label: rivalName,
                score: rivalScore,
                color: VlColors.accentPurple),
          ],
        ),
        const SizedBox(height: 12),
        PracticeQuestion(
          question: q,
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
                  index >= questions.length - 1 ? 'View results' : 'Next'),
            ),
          ),
      ],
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
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
