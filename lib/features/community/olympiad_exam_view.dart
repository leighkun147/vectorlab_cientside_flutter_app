import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/vl_colors.dart';
import '../../data/api_client.dart';
import '../../models/question.dart';
import '../../models/study_models.dart';
import '../../state/app_controller.dart';

/// Live olympiad exam — questions without answer keys; server grades on submit.
class OlympiadExamView extends ConsumerStatefulWidget {
  const OlympiadExamView({
    super.key,
    required this.olympiadId,
    required this.title,
    required this.bundleName,
    required this.durationMinutes,
    required this.onExit,
  });

  final String olympiadId;
  final String title;
  final String bundleName;
  final int durationMinutes;
  final VoidCallback onExit;

  @override
  ConsumerState<OlympiadExamView> createState() => _OlympiadExamViewState();
}

class _OlympiadExamViewState extends ConsumerState<OlympiadExamView> {
  bool _loading = true;
  String? _error;
  List<VlQuestion> _questions = [];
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
      final bundle = await api.olympiadBundle(widget.bundleName);
      final raw = bundle['questions'];
      final list = <VlQuestion>[];
      if (raw is List) {
        for (var i = 0; i < raw.length; i++) {
          final e = raw[i];
          if (e is! Map) continue;
          final m = Map<String, dynamic>.from(e);
          // Client-safe: no correct index / explanation from server.
          list.add(
            VlQuestion(
              id: (m['id'] ?? 'oly_$i').toString(),
              question: (m['question'] ?? '').toString(),
              options: (m['options'] is List)
                  ? (m['options'] as List).map((o) => o.toString()).toList()
                  : const [],
              correctAnswerIndex: -1,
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
      _secondsLeft = widget.durationMinutes * 60;
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_secondsLeft <= 1) {
          _timer?.cancel();
          _submit(auto: true);
          return;
        }
        setState(() => _secondsLeft -= 1);
      });
      if (!mounted) return;
      setState(() {
        _questions = list;
        _loading = false;
      });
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

  Future<void> _submit({bool auto = false}) async {
    if (_submitting || _result != null) return;
    setState(() => _submitting = true);
    _timer?.cancel();
    final answers = <String>[];
    for (var i = 0; i < _questions.length; i++) {
      final sel = _answers[i];
      answers.add(sel == null ? '' : _letter(sel));
    }
    final elapsed = _startedAt == null
        ? null
        : DateTime.now().difference(_startedAt!).inSeconds;
    final api = ref.read(apiClientProvider);
    try {
      final res = await api.olympiadSubmit(
        olympiadId: widget.olympiadId,
        answers: answers,
        timeTakenSeconds: elapsed,
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _submitting = false;
      });
      ref.read(appControllerProvider).showToast(
            auto ? 'Time up — submitted' : 'Olympiad submitted',
          );
    } on ApiException catch (e) {
      try {
        final backup = await api.olympiadSubmit(
          olympiadId: widget.olympiadId,
          answers: answers,
          timeTakenSeconds: elapsed,
          backup: true,
        );
        if (!mounted) return;
        setState(() {
          _result = backup;
          _submitting = false;
        });
      } catch (_) {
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
              'Graded on the server — answer keys never left the cloud.',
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
                onTap: () => setState(() => _answers[_index] = i),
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
              onPressed: _index > 0 ? () => setState(() => _index -= 1) : null,
              child: const Text('Prev'),
            ),
            const Spacer(),
            if (_index < _questions.length - 1)
              FilledButton(
                onPressed: () => setState(() => _index += 1),
                style: FilledButton.styleFrom(
                  backgroundColor: VlColors.accentOrange,
                  foregroundColor: Colors.black,
                ),
                child: const Text('Next'),
              )
            else
              FilledButton(
                onPressed: _submitting ? null : () => _submit(),
                style: FilledButton.styleFrom(
                  backgroundColor: VlColors.accentGreen,
                  foregroundColor: Colors.black,
                ),
                child: Text(_submitting ? 'Submitting…' : 'Submit'),
              ),
          ],
        ),
      ],
    );
  }
}
