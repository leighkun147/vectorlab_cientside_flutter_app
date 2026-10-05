import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_math_fork/flutter_math.dart';

import '../../../core/theme/vl_colors.dart';

/// Lightweight markdown + inline `$...$` / `$$...$$` LaTeX (TMA MdLatex).
class MdLatexText extends StatelessWidget {
  const MdLatexText(
    this.text, {
    super.key,
    this.style,
    this.inline = false,
  });

  final String? text;
  final TextStyle? style;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final raw = (text ?? '').trim();
    if (raw.isEmpty) return const SizedBox.shrink();

    final base = style ??
        const TextStyle(
          fontSize: 15,
          height: 1.7,
          color: VlColors.text,
        );

    // Fast path: no math delimiters.
    final normalized = _normalizeDelimiters(raw);
    if (!normalized.contains(r'$') &&
        !normalized.contains(r'\(') &&
        !normalized.contains(r'\[')) {
      return _markdown(context, normalized, base);
    }

    final parts = _splitMath(normalized);
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final part in parts)
              if (part.isMath)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxW),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Math.tex(
                          part.text,
                          mathStyle:
                              inline ? MathStyle.text : MathStyle.display,
                          textStyle: base,
                          onErrorFallback: (_) => Text(
                            part.text,
                            style: base,
                            softWrap: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else
                _markdown(context, part.text, base),
          ],
        );
      },
    );
  }

  Widget _markdown(BuildContext context, String data, TextStyle base) {
    final trimmed = data.trim();
    if (trimmed.isEmpty) return const SizedBox.shrink();
    return MarkdownBody(
      data: trimmed,
      shrinkWrap: true,
      softLineBreak: true,
      styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
        p: base,
        strong: base.copyWith(fontWeight: FontWeight.w700),
        h1: base.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
        h2: base.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
        listBullet: base,
      ),
    );
  }

  /// Convert `\(...\)` / `\[...\]` to `$...$` / `$$...$$` (TMA MdLatex).
  static String _normalizeDelimiters(String input) {
    var out = input.replaceAllMapped(
      RegExp(r'\\\[([\s\S]+?)\\\]'),
      (m) => '\$\$${m.group(1)}\$\$',
    );
    out = out.replaceAllMapped(
      RegExp(r'\\\(([\s\S]+?)\\\)'),
      (m) => '\$${m.group(1)}\$',
    );
    return out;
  }

  static List<({String text, bool isMath})> _splitMath(String input) {
    final out = <({String text, bool isMath})>[];
    final re = RegExp(r'\$\$([\s\S]+?)\$\$|\$([^\$]+?)\$');
    var start = 0;
    for (final m in re.allMatches(input)) {
      if (m.start > start) {
        out.add((text: input.substring(start, m.start), isMath: false));
      }
      final tex = (m.group(1) ?? m.group(2) ?? '').trim();
      if (tex.isNotEmpty) out.add((text: tex, isMath: true));
      start = m.end;
    }
    if (start < input.length) {
      out.add((text: input.substring(start), isMath: false));
    }
    return out;
  }
}
