import 'package:flutter/material.dart';

import '../../../core/theme/vl_colors.dart';
import '../../../models/study_models.dart';
import 'md_latex_text.dart';

const _learnXp = 10;
const _letters = ['A', 'B', 'C', 'D', 'E', 'F'];
final _blankRe = RegExp(r'_{3,}|—{2,}|–{3,}|-{4,}');

/// Mirrors TMA `LearnCardViewer.jsx`.
class LearnCardViewer extends StatefulWidget {
  const LearnCardViewer({
    super.key,
    required this.session,
    required this.onClose,
    this.onCompleted,
    this.onAwardXp,
  });

  final LearnSession session;
  final VoidCallback onClose;
  final VoidCallback? onCompleted;
  final void Function(int xp)? onAwardXp;

  @override
  State<LearnCardViewer> createState() => _LearnCardViewerState();
}

class _LearnCardViewerState extends State<LearnCardViewer> {
  int _index = 0;
  final Set<int> _viewed = {};

  List<LearnCard> get _cards => widget.session.cards;
  int get _total => _cards.length;
  int get _safeIndex =>
      _total == 0 ? 0 : (_index.clamp(0, _total - 1));

  @override
  void initState() {
    super.initState();
    if (_total > 0) _viewed.add(0);
  }

  @override
  void didUpdateWidget(covariant LearnCardViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.cards != widget.session.cards) {
      _index = 0;
      _viewed
        ..clear()
        ..addAll(_total > 0 ? {0} : {});
    }
  }

  void _markViewed(int i) {
    setState(() => _viewed.add(i));
    if (_total > 0 && _viewed.length >= _total) {
      widget.onCompleted?.call();
    }
  }

  void _awardIfCorrect(bool correct) {
    if (correct) widget.onAwardXp?.call(_learnXp);
  }

  String _theoryText(Map<String, dynamic> payload) {
    if (payload['text'] != null) return payload['text'].toString();
    final chunks = <String>[];
    if (payload['title'] != null) {
      chunks.add('**${payload['title']}**');
    }
    if (payload['content'] != null) {
      chunks.add(payload['content'].toString());
    }
    final takeaways = payload['key_takeaways'];
    if (takeaways is List && takeaways.isNotEmpty) {
      chunks.add(takeaways.map((t) => '- $t').join('\n'));
    }
    return chunks.join('\n\n');
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'exercise_multiple_choice':
        return 'Choose';
      case 'exercise_true_false':
        return 'True or false';
      case 'exercise_fill_blank':
        return 'Fill in';
      default:
        return 'Read';
    }
  }

  bool _isCorrectMcq(dynamic opt, int idx, dynamic correct) {
    if (correct == null) return false;
    if (correct is num) return idx == correct.toInt();
    final c = correct.toString().trim();
    if (RegExp(r'^[A-Fa-f]$').hasMatch(c)) {
      return idx < _letters.length && _letters[idx] == c.toUpperCase();
    }
    return c == opt.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    if (_total == 0) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: widget.onClose,
                icon: const Icon(Icons.arrow_back, size: 16),
                label: const Text('Back'),
                style: TextButton.styleFrom(foregroundColor: VlColors.hint),
              ),
            ),
            const Spacer(),
            Image.asset(
              'assets/emoji/study-bulb.webp',
              width: 96,
              height: 96,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.lightbulb_outline,
                size: 64,
                color: VlColors.hint,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No learning cards for this',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: VlColors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.session.topic,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: VlColors.hint),
            ),
            const Spacer(),
          ],
        ),
      );
    }

    final card = _cards[_safeIndex];
    final type = card.type.toLowerCase();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TextButton.icon(
                onPressed: widget.onClose,
                icon: const Icon(Icons.arrow_back, size: 16),
                label: const Text('Back'),
                style: TextButton.styleFrom(foregroundColor: VlColors.hint),
              ),
              const Spacer(),
              Text(
                '${_safeIndex + 1} / $_total',
                style: const TextStyle(
                  fontSize: 11,
                  color: VlColors.hint,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: (_safeIndex + 1) / _total,
              minHeight: 2,
              backgroundColor: Colors.white.withValues(alpha: 0.06),
              color: VlColors.accentGreen.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _typeLabel(type).toUpperCase(),
            style: const TextStyle(
              fontSize: 10,
              letterSpacing: 1.4,
              color: VlColors.hint,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.session.topic,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: VlColors.text,
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: SingleChildScrollView(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: KeyedSubtree(
                  key: ValueKey(card.id),
                  child: _buildCard(type, card.payload),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: _safeIndex == 0
                      ? null
                      : () {
                          setState(() => _index = _safeIndex - 1);
                          _markViewed(_index);
                        },
                  child: const Text('Previous'),
                ),
              ),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    _markViewed(_safeIndex);
                    if (_safeIndex >= _total - 1) {
                      widget.onClose();
                    } else {
                      setState(() => _index = _safeIndex + 1);
                      _markViewed(_index);
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: VlColors.accentGreen,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    _safeIndex >= _total - 1 ? 'Done' : 'Next',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCard(String type, Map<String, dynamic> payload) {
    switch (type) {
      case 'exercise_multiple_choice':
        return _McqCard(
          payload: payload,
          isCorrect: _isCorrectMcq,
          onAnswered: (ok) {
            _awardIfCorrect(ok);
            _markViewed(_safeIndex);
          },
        );
      case 'exercise_true_false':
        return _TrueFalseCard(
          payload: payload,
          onAnswered: (ok) {
            _awardIfCorrect(ok);
            _markViewed(_safeIndex);
          },
        );
      case 'exercise_fill_blank':
        return _FillBlankCard(
          payload: payload,
          onAnswered: (ok) {
            _awardIfCorrect(ok);
            _markViewed(_safeIndex);
          },
        );
      default:
        return MdLatexText(_theoryText(payload));
    }
  }
}

class _McqCard extends StatefulWidget {
  const _McqCard({
    required this.payload,
    required this.isCorrect,
    required this.onAnswered,
  });

  final Map<String, dynamic> payload;
  final bool Function(dynamic opt, int idx, dynamic correct) isCorrect;
  final void Function(bool correct) onAnswered;

  @override
  State<_McqCard> createState() => _McqCardState();
}

class _McqCardState extends State<_McqCard> {
  dynamic _picked;

  @override
  Widget build(BuildContext context) {
    final options = (widget.payload['options'] as List? ?? const []);
    final correct = widget.payload['correct_answer'];
    final locked = _picked != null;
    final pickedCorrect = locked &&
        options.asMap().entries.any(
              (e) =>
                  e.value == _picked &&
                  widget.isCorrect(e.value, e.key, correct),
            );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MdLatexText(
          widget.payload['question']?.toString(),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: VlColors.text,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        for (var idx = 0; idx < options.length; idx++) ...[
          if (idx > 0) const SizedBox(height: 8),
          Builder(
            builder: (context) {
              final opt = options[idx];
              final isCorrect = widget.isCorrect(opt, idx, correct);
              final isPicked = opt == _picked;
              Color border = Colors.white.withValues(alpha: 0.08);
              Color bg = Colors.transparent;
              if (locked && isCorrect) {
                border = VlColors.accentGreen.withValues(alpha: 0.4);
                bg = VlColors.accentGreen.withValues(alpha: 0.07);
              } else if (locked && isPicked && !isCorrect) {
                border = VlColors.accentRed.withValues(alpha: 0.35);
                bg = VlColors.accentRed.withValues(alpha: 0.06);
              }
              return Opacity(
                opacity: locked && !isPicked && !isCorrect ? 0.4 : 1,
                child: Material(
                  color: bg,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: locked
                        ? null
                        : () {
                            setState(() => _picked = opt);
                            widget.onAnswered(isCorrect);
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: locked && isCorrect
                                ? VlColors.accentGreen
                                : Colors.white.withValues(alpha: 0.05),
                            child: Text(
                              _letters[idx],
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: locked && isCorrect
                                    ? Colors.black
                                    : VlColors.hint,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: MdLatexText(
                              opt.toString(),
                              inline: true,
                              style: const TextStyle(
                                fontSize: 14,
                                color: VlColors.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
        if (locked && pickedCorrect)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Correct · +$_learnXp XP',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: VlColors.accentGreen,
              ),
            ),
          ),
        if (locked && widget.payload['explanation'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(color: Colors.white.withValues(alpha: 0.06)),
                const SizedBox(height: 8),
                MdLatexText(widget.payload['explanation']?.toString()),
              ],
            ),
          ),
      ],
    );
  }
}

class _TrueFalseCard extends StatefulWidget {
  const _TrueFalseCard({required this.payload, required this.onAnswered});
  final Map<String, dynamic> payload;
  final void Function(bool correct) onAnswered;

  @override
  State<_TrueFalseCard> createState() => _TrueFalseCardState();
}

class _TrueFalseCardState extends State<_TrueFalseCard> {
  bool? _picked;

  @override
  Widget build(BuildContext context) {
    final correct = widget.payload['correct_answer'] == true ||
        widget.payload['is_correct'] == true;
    final locked = _picked != null;
    final pickedCorrect = locked && _picked == correct;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MdLatexText(
          widget.payload['statement']?.toString(),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: VlColors.text,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            for (final val in [true, false]) ...[
              if (!val) const SizedBox(width: 8),
              Expanded(
                child: Opacity(
                  opacity: locked && val != correct && _picked != val ? 0.35 : 1,
                  child: OutlinedButton(
                    onPressed: locked
                        ? null
                        : () {
                            setState(() => _picked = val);
                            widget.onAnswered(val == correct);
                          },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(
                        color: locked && val == correct
                            ? VlColors.accentGreen.withValues(alpha: 0.4)
                            : locked && _picked == val && val != correct
                                ? VlColors.accentRed.withValues(alpha: 0.35)
                                : Colors.white.withValues(alpha: 0.08),
                      ),
                      backgroundColor: locked && val == correct
                          ? VlColors.accentGreen.withValues(alpha: 0.07)
                          : null,
                      foregroundColor: locked && val == correct
                          ? VlColors.accentGreen
                          : VlColors.text,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(val ? 'True' : 'False'),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (locked && pickedCorrect)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'Correct · +$_learnXp XP',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: VlColors.accentGreen,
              ),
            ),
          ),
        if (locked && widget.payload['explanation'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: MdLatexText(widget.payload['explanation']?.toString()),
          ),
      ],
    );
  }
}

class _FillBlankCard extends StatefulWidget {
  const _FillBlankCard({required this.payload, required this.onAnswered});
  final Map<String, dynamic> payload;
  final void Function(bool correct) onAnswered;

  @override
  State<_FillBlankCard> createState() => _FillBlankCardState();
}

class _FillBlankCardState extends State<_FillBlankCard> {
  late final List<String> _parts;
  late final List<TextEditingController> _controllers;
  bool _checked = false;
  bool _ok = false;

  @override
  void initState() {
    super.initState();
    final prompt = (widget.payload['sentence'] ??
            widget.payload['question'] ??
            '')
        .toString();
    _parts = prompt.split(_blankRe);
    final blankCount =
        (_parts.length - 1).clamp(1, 8);
    _controllers =
        List.generate(blankCount, (_) => TextEditingController());
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _expected =>
      (widget.payload['correct_answer'] ?? '')
          .toString()
          .split(',')
          .map((s) => s.trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toList();

  void _check() {
    final vals = _controllers.map((c) => c.text).toList();
    final ok = vals.asMap().entries.every((e) {
      final want =
          e.key < _expected.length ? _expected[e.key] : _expected.join(' ');
      return e.value.trim().toLowerCase() == want;
    });
    setState(() {
      _checked = true;
      _ok = ok;
    });
    widget.onAnswered(ok);
  }

  @override
  Widget build(BuildContext context) {
    final bank = (widget.payload['word_bank'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    final hasInline = _parts.length > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasInline)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 0; i < _parts.length; i++) ...[
                Text(
                  _parts[i],
                  style: const TextStyle(fontSize: 15, color: VlColors.text),
                ),
                if (i < _controllers.length)
                  SizedBox(
                    width: 96,
                    child: TextField(
                      controller: _controllers[i],
                      enabled: !_checked,
                      style: const TextStyle(fontSize: 14, color: VlColors.text),
                      decoration: const InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          )
        else ...[
          MdLatexText(widget.payload['sentence']?.toString() ??
              widget.payload['question']?.toString()),
          const SizedBox(height: 12),
          for (final c in _controllers)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: c,
                enabled: !_checked,
                style: const TextStyle(color: VlColors.text),
                decoration: const InputDecoration(
                  hintText: 'Your answer',
                  hintStyle: TextStyle(color: VlColors.hint),
                ),
              ),
            ),
        ],
        if (bank.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final w in bank)
                ActionChip(
                  label: Text(w, style: const TextStyle(fontSize: 12)),
                  onPressed: _checked
                      ? null
                      : () {
                          final empty = _controllers.indexWhere(
                            (c) => c.text.trim().isEmpty,
                          );
                          if (empty >= 0) {
                            setState(() => _controllers[empty].text = w);
                          }
                        },
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        if (!_checked)
          FilledButton(
            onPressed: _check,
            style: FilledButton.styleFrom(
              backgroundColor: VlColors.accentBlue,
              foregroundColor: Colors.white,
            ),
            child: const Text('Check'),
          ),
        if (_checked && _ok)
          const Text(
            'Correct · +$_learnXp XP',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: VlColors.accentGreen,
            ),
          ),
        if (_checked && !_ok)
          MdLatexText(
            'Answer: ${widget.payload['correct_answer']}',
            style: const TextStyle(fontSize: 13, color: VlColors.hint),
          ),
        if (_checked && widget.payload['explanation'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: MdLatexText(widget.payload['explanation']?.toString()),
          ),
      ],
    );
  }
}
