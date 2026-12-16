import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/salary/income_chart_data.dart';
import '../../../l10n/app_strings.dart';
import '../../../l10n/teacher_income_strings.dart';
import '../salary_statement_blocks.dart';

/// Горизонтальные полосы с суммой и долей: «По группам» и «По центрам».
/// Сортировка по убыванию с устойчивым вторичным ключом (см. `buildTopBars`).
class IncomeBarsChart extends StatelessWidget {
  const IncomeBarsChart({
    super.key,
    required this.bars,
    required this.keyPrefix,
  });

  final List<IncomeBar> bars;

  /// Префикс ключей строк: `<prefix>-<ключ полосы>`.
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final maxAmount =
        bars.fold<int>(0, (m, b) => b.amountDirams > m ? b.amountDirams : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in bars)
          Semantics(
            container: true,
            label: s.incomeSegmentSemantics(b.label, b.amountDirams, b.percent),
            excludeSemantics: true,
            child: Padding(
              key: Key('$keyPrefix-${b.key}'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(b.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14, color: context.ink)),
                      ),
                      const SizedBox(width: 8),
                      Text(statementMoney(s, b.amountDirams),
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: context.ink,
                              fontFeatures: LiniyaType.tabular)),
                      SizedBox(
                        width: 46,
                        child: Text('${b.percent}%',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                                fontSize: 13,
                                color: context.inkSubtle,
                                fontFeatures: LiniyaType.tabular)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 10,
                    child: CustomPaint(
                      painter: _BarPainter(
                        fraction:
                            maxAmount == 0 ? 0 : b.amountDirams / maxAmount,
                        color: b.isOthers ? context.chartOther : context.accent,
                        track: context.hairline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(
      {required this.fraction, required this.color, required this.track});

  final double fraction;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, r), Paint()..color = track);
    final w = size.width * fraction.clamp(0.0, 1.0);
    if (w <= 0) return;
    final width = w < size.height ? size.height : w;
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, width, size.height), r),
        Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) =>
      old.fraction != fraction || old.color != color || old.track != track;
}
