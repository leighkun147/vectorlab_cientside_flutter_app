import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../models/question.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';

const olympiadSessionPrefix = 'vl_oly_session_v1';
const olympiadPendingPrefix = 'vl_oly_pending_v1';

/// Per-account key. A missing uid means the row must not be written.
String? olympiadPrefsKey(String prefix, String? uid) {
  if (uid == null || uid.isEmpty) return null;
  return '${prefix}_$uid';
}

/// Live olympiad exam. Same rules as the Mini App: pack by olympiad id,
/// wall-clock end time, local score, submit only in the final 25%.
class OlympiadExamView extends ConsumerStatefulWidget {
  const OlympiadExamView({
    super.key,
    required this.olympiadId,
    required this.title,
    required this.endTime,
    required this.startTime,
    required this.onExit,
  });

  final String olympiadId;
  final String title;
  final DateTime endTime;
  final DateTime startTime;
  final VoidCallback onExit;

  @override
  ConsumerState<OlympiadExamView> createState() => _OlympiadExamViewState();
}

class _OlympiadExamViewState extends ConsumerState<OlympiadExamView> {
  bool _loading = true;
  String? _error;
  List<VlQuestion> _questions = [];
  List<int> _keys = [];
  final Map<int, int> _answers = {};
  int _index = 0;
  int _secondsLeft = 0;
  Timer? _timer;
  bool _submitting = false;
  Map<String, dynamic>? _result;
  DateTime? _startedAt;

  @override
  void initState() {
    super.initState();
    Future.microtask(_bootstrap);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = ref.read(apiClientProvider);
    try {
      await api.olympiadRegister(widget.olympiadId);
      await api.olympiadStartAck(widget.olympiadId);
      final bundle = await api.olympiadBundle(widget.olympiadId);
      final raw = bundle['questions'];
      final list = <VlQuestion>[];
      final keys = <int>[];
      if (raw is List) {
        for (var i = 0; i < raw.length; i++) {
          final e = raw[i];
          if (e is! Map) continue;
          final m = Map<String, dynamic>.from(e);
          final key = int.tryParse('${m['correctIndex'] ?? m['correct_answer_index'] ?? 0}') ?? 0;
          keys.add(key);
          list.add(
            VlQuestion(
              id: (m['id'] ?? 'oly_$i').toString(),
              question: (m['question'] ?? '').toString(),
              options: (m['options'] is List)
                  ? (m['options'] as List).map((o) => o.toString()).toList()
                  : const [],
              correctAnswerIndex: key,
              explanation: '',
              subject: 'olympiad',
              chapter: widget.title,
              subChapter: (m['topic'] ?? '').toString(),
            ),
          );
        }
      }
      if (list.isEmpty) {
        throw ApiException('Olympiad questions unavailable');
      }
      _startedAt = DateTime.now();
      _secondsLeft = _remainingSeconds();
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _result != null) return;
        final left = _remainingSeconds();
        if (left <= 0) {
          _timer?.cancel();
          setState(() => _secondsLeft = 0);
          _submit(auto: true);
          return;
        }
        setState(() => _secondsLeft = left);
      });
      if (!mounted) return;
      setState(() {
        _questions = list;
        _keys = keys;
        _loading = false;
      });
      await _restoreSession();
      if (_secondsLeft <= 0) _submit(auto: true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _letter(int idx) => String.fromCharCode(65 + idx);

  int _remainingSeconds() {
    final left = widget.endTime.difference(DateTime.now()).inSeconds;
    return left < 0 ? 0 : left;
  }

  /// Mini App: manual submit opens at 75% of the shared window.
  bool get _submitWindowOpen {
    if (_secondsLeft <= 0) return true;
    final windowMs = widget.endTime.difference(widget.startTime).inMilliseconds;
    if (windowMs <= 0) return true;
    final opens = widget.startTime.add(
      Duration(milliseconds: (windowMs * 0.75).round()),
    );
    return !DateTime.now().isBefore(opens);
  }

  String? get _accountUid => ref.read(appControllerProvider).userUid;

  Future<void> _persistSession() async {
    final key = olympiadPrefsKey(olympiadSessionPrefix, _accountUid);
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(olympiadSessionPrefix);
    await prefs.setString(
      key,
      jsonEncode({
        'uid': _accountUid,
        'olympiadId': widget.olympiadId,
        'answers': _answers.map((k, v) => MapEntry('$k', v)),
        'index': _index,
        'startedAt': _startedAt?.toIso8601String(),
      }),
    );
  }

  Future<void> _restoreSession() async {
    final uid = _accountUid;
    final key = olympiadPrefsKey(olympiadSessionPrefix, uid);
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(olympiadSessionPrefix);
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return;
    final decoded = jsonDecode(raw);
    if (decoded is! Map ||
        decoded['uid']?.toString() != uid ||
        decoded['olympiadId']?.toString() != widget.olympiadId) {
      return;
    }
    final answers = <int, int>{};
    final rawAnswers = decoded['answers'];
    if (rawAnswers is Map) {
      rawAnswers.forEach((answerKey, value) {
        final i = int.tryParse('$answerKey');
        final sel = int.tryParse('$value');
        if (i != null && sel != null && i >= 0 && i < _questions.length) {
          answers[i] = sel;
        }
      });
    }
    final idx = int.tryParse('${decoded['index'] ?? 0}') ?? 0;
    final started = DateTime.tryParse('${decoded['startedAt'] ?? ''}');
    if (!mounted) return;
    setState(() {
      _answers
        ..clear()
        ..addAll(answers);
      _index = idx.clamp(0, _questions.length - 1);
      if (started != null) _startedAt = started;
    });
  }

  Future<void> _clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    final sessionKey = olympiadPrefsKey(olympiadSessionPrefix, _accountUid);
    final pendingKey = olympiadPrefsKey(olympiadPendingPrefix, _accountUid);
    if (sessionKey != null) await prefs.remove(sessionKey);
    if (pendingKey != null) await prefs.remove(pendingKey);
    await prefs.remove(olympiadSessionPrefix);
    await prefs.remove(olympiadPendingPrefix);
  }

  Future<void> _savePending(int score, int elapsed) async {
    final uid = _accountUid;
    final key = olympiadPrefsKey(olympiadPendingPrefix, uid);
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(olympiadPendingPrefix);
    await prefs.setString(
      key,
      jsonEncode({
        'uid': uid,
        'olympiadId': widget.olympiadId,
        'score': score,
        'timeTakenSeconds': elapsed,
      }),
    );
  }

  int _localScore() {
    if (_questions.isEmpty) return 0;
    var correct = 0;
    for (var i = 0; i < _questions.length; i++) {
      final sel = _answers[i];
      final key = i < _keys.length ? _keys[i] : _questions[i].correctAnswerIndex;
      if (sel != null && sel == key) correct += 1;
    }
    return ((correct / _questions.length) * 100).round();
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitting || _result != null) return;
    if (!auto && !_submitWindowOpen) return;
    setState(() => _submitting = true);
    _timer?.cancel();
    final answers = <String>[];
    for (var i = 0; i < _questions.length; i++) {
      final sel = _answers[i];
      answers.add(sel == null ? '' : _letter(sel));
    }
    final elapsed = _startedAt == null
        ? 0
        : DateTime.now().difference(_startedAt!).inSeconds;
    final score = _localScore();
    final api = ref.read(apiClientProvider);
    try {
      final res = await api.olympiadSubmit(
        olympiadId: widget.olympiadId,
        answers: answers,
        score: score,
        timeTakenSeconds: elapsed,
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _submitting = false;
      });
      await _clearSession();
      ref.read(appControllerProvider).showToast(
            auto ? 'Time up — submitted' : 'Olympiad submitted',
          );
    } on ApiException catch (e) {
      try {
        final backup = await api.olympiadSubmit(
          olympiadId: widget.olympiadId,
          answers: answers,
          score: score,
          timeTakenSeconds: elapsed,
          backup: true,
        );
        if (!mounted) return;
        setState(() {
          _result = backup;
          _submitting = false;
        });
        await _clearSession();
      } catch (_) {
        await _savePending(score, elapsed);
        if (!mounted) return;
        setState(() => _submitting = false);
        ref.read(appControllerProvider).showToast(
              e.message,
              type: ToastType.error,
            );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ref.read(appControllerProvider).showToast(
            'Submit failed',
            type: ToastType.error,
          );
    }
  }

  String get _clock {
    final m = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final s = (_secondsLeft % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: CircularProgressIndicator(color: VlColors.accentOrange),
        ),
      );
    }
    if (_error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_error!, style: const TextStyle(color: VlColors.accentRed)),
          const SizedBox(height: 12),
          TextButton(onPressed: widget.onExit, child: const Text('Back')),
        ],
      );
    }
    if (_result != null) {
      final score = _result!['score'] ??
          (_result!['graded'] is Map ? (_result!['graded'] as Map)['score'] : null);
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: VlColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          children: [
            const Icon(Icons.military_tech, color: VlColors.accentOrange, size: 40),
            const SizedBox(height: 12),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: VlColors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Score ${score ?? '—'}',
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: VlColors.accentOrange,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Score saved. Rankings publish after the exam ends.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: VlColors.hint),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: widget.onExit,
              style: FilledButton.styleFrom(
                backgroundColor: VlColors.accentOrange,
                foregroundColor: Colors.black,
              ),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    }

    final q = _questions[_index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: VlColors.text,
                ),
              ),
            ),
            Text(
              _clock,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: _secondsLeft < 60
                    ? VlColors.accentRed
                    : VlColors.accentOrange,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Q ${_index + 1} / ${_questions.length} · no answer reveal',
          style: const TextStyle(fontSize: 11, color: VlColors.hint),
        ),
        const SizedBox(height: 12),
        Text(
          q.question,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: VlColors.text,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < q.options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: _answers[_index] == i
                  ? VlColors.accentOrange.withValues(alpha: 0.15)
                  : VlColors.card,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: () {
                  setState(() => _answers[_index] = i);
                  _persistSession();
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _answers[_index] == i
                          ? VlColors.accentOrange
                          : Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Text(
                    '${_letter(i)}. ${q.options[i]}',
                    style: const TextStyle(color: VlColors.text, fontSize: 13),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            TextButton(
              onPressed: _index > 0
                  ? () {
                      setState(() => _index -= 1);
                      _persistSession();
                    }
                  : null,
              child: const Text('Prev'),
            ),
            const Spacer(),
            if (_index < _questions.length - 1)
              FilledButton(
                onPressed: () {
                  setState(() => _index += 1);
                  _persistSession();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: VlColors.accentOrange,
                  foregroundColor: Colors.black,
                ),
                child: const Text('Next'),
              ),
            FilledButton(
              onPressed: (_submitting || !_submitWindowOpen) ? null : () => _submit(),
              style: FilledButton.styleFrom(
                backgroundColor: VlColors.accentGreen,
                foregroundColor: Colors.black,
              ),
              child: Text(
                _submitting
                    ? 'Submitting…'
                    : _submitWindowOpen
                        ? 'Submit'
                        : 'Submit opens later',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
