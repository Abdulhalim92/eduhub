import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/salary/income_chart_data.dart';
import '../../../l10n/app_strings.dart';
import '../../../l10n/teacher_income_strings.dart';
import '../salary_statement_blocks.dart';
import 'income_chart_colors.dart';

/// «Из чего складывается доход»: кольцо по схемам и премиям. В центре сумма
/// начислено; легенда: цвет, название, сумма и целый процент (в сумме 100).
/// Аванс и штрафы — не сегменты, а удержания: подпись под диаграммой.
class IncomeDonutChart extends StatelessWidget {
  const IncomeDonutChart({
    super.key,
    required this.slices,
    required this.accruedDirams,
    this.advanceDirams = 0,
    this.penaltyDirams = 0,
    this.showDeductions = false,
  });

  final List<IncomeSlice> slices;

  /// Сумма «начислено» в центре кольца.
  final int accruedDirams;
  final int advanceDirams;
  final int penaltyDirams;

  /// Показывать подпись об удержаниях (только когда ручные записи учитываются).
  final bool showDeductions;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final colors = [for (final x in slices) incomeSliceColor(context, x.kind)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ExcludeSemantics(
            child: SizedBox(
              key: const Key('incomeDonut'),
              width: 172,
              height: 172,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size.square(172),
                    painter: _DonutPainter(
                      amounts: [for (final x in slices) x.amountDirams],
                      colors: colors,
                      track: context.hairline,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 34),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(statementMoney(s, accruedDirams),
                              key: const Key('incomeDonutTotal'),
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: context.ink,
                                  fontFeatures: LiniyaType.tabular)),
                        ),
                        Text(s.incomeDonutCenterCaption,
                            style: TextStyle(
                                fontSize: 12, color: context.inkSubtle)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < slices.length; i++)
          _LegendRow(slice: slices[i], color: colors[i]),
        if (showDeductions && (advanceDirams > 0 || penaltyDirams > 0))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              s.incomeDeductionsCaption(advanceDirams, penaltyDirams),
              key: const Key('incomeDeductions'),
              style: TextStyle(
                  fontSize: 12, height: 1.35, color: context.inkSubtle),
            ),
          ),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.slice, required this.color});

  final IncomeSlice slice;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final name = s.incomeSliceName(slice.kind);
    final money = statementMoney(s, slice.amountDirams);
    return Semantics(
      container: true,
      label: s.incomeSegmentSemantics(name, slice.amountDirams, slice.percent),
      excludeSemantics: true,
      child: Padding(
        key: Key('incomeLegend-${slice.kind.name}'),
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(name,
                  style: TextStyle(fontSize: 14, color: context.ink)),
            ),
            const SizedBox(width: 8),
            Text(money,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.ink,
                    fontFeatures: LiniyaType.tabular)),
            SizedBox(
              width: 46,
              child: Text('${slice.percent}%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      fontSize: 13,
                      color: context.inkSubtle,
                      fontFeatures: LiniyaType.tabular)),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(
      {required this.amounts, required this.colors, required this.track});

  final List<int> amounts;
  final List<Color> colors;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 24.0;
    final rect = Rect.fromLTWH(
        stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    final total = amounts.fold<int>(0, (s, a) => s + a);
    if (total <= 0) return;
    // Зазор между сегментами, если их больше одного.
    final gap = amounts.length > 1 ? 0.03 : 0.0;
    var start = -math.pi / 2;
    for (var i = 0; i < amounts.length; i++) {
      final sweep = math.pi * 2 * amounts[i] / total;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt
        ..color = colors[i];
      final drawn = math.max(sweep - gap, 0.0001);
      canvas.drawArc(rect, start + gap / 2, drawn, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.amounts.join(',') != amounts.join(',') ||
      old.track != track ||
      old.colors.join(',') != colors.join(',');
}
