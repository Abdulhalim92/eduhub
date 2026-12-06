import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/materials/material_content_logic.dart';

/// Показ конспекта: заголовки, маркированные списки и **жирный**. Собственный лёгкий рендер
/// на `Text.rich`, без внешних зависимостей. Разметка разбирается `parseNote`.
class NoteView extends StatelessWidget {
  const NoteView({super.key, required this.body});

  final String body;

  static double _headingSize(int level) => switch (level) {
        1 => 22,
        2 => 19,
        _ => 17,
      };

  @override
  Widget build(BuildContext context) {
    final blocks = parseNote(body);
    final base = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    TextSpan spans(NoteBlock b, TextStyle style) => TextSpan(
          style: style,
          children: [
            for (final sp in b.spans)
              TextSpan(
                  text: sp.text,
                  style: sp.bold
                      ? const TextStyle(fontWeight: FontWeight.w800)
                      : null),
          ],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final b in blocks)
          switch (b.kind) {
            NoteBlockKind.heading => Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text.rich(spans(
                    b,
                    base.copyWith(
                        fontSize: _headingSize(b.level),
                        fontWeight: FontWeight.w800,
                        color: LiniyaColors.heading))),
              ),
            NoteBlockKind.bullet => Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text('•', style: base),
                    ),
                    Expanded(child: Text.rich(spans(b, base))),
                  ],
                ),
              ),
            NoteBlockKind.paragraph => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text.rich(spans(b, base)),
              ),
          },
      ],
    );
  }
}
