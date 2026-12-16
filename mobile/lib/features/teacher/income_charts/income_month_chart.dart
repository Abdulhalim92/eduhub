import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/salary/income_chart_data.dart';
import '../../../l10n/app_strings.dart';
import '../../../l10n/teacher_income_strings.dart';

/// «По месяцам»: столбцы последних 6 месяцев (начислено), месяцы выбранного
/// периода подсвечены. Сумма столбца — в подписи над диаграммой; нажатие на
/// столбец выбирает месяц. Ось месяцев подписана.
class IncomeMonthChart extends StatefulWidget {
  const IncomeMonthChart({super.key, required this.bars});

  final List<IncomeMonthBar> bars;

  @override
  State<IncomeMonthChart> createState() => _IncomeMonthChartState();
}

class _IncomeMonthChartState extends State<IncomeMonthChart> {
  int? _selected;

  int get _index {
    final i = _selected;
    if (i != null && i < widget.bars.length) return i;
    // По умолчанию — последний подсвеченный месяц, иначе последний.
    for (var k = widget.bars.length - 1; k >= 0; k--) {
      if (widget.bars[k].highlighted) return k;
    }
    return widget.bars.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final bars = widget.bars;
    if (bars.isEmpty) return const SizedBox.shrink();
    final sel = bars[_index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            s.incomeMonthBarSemantics(
                sel.month.year, sel.month.month, sel.amountDirams,
                inProgress: sel.inProgress),
            key: const Key('incomeMonthCaption'),
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w700, color: context.ink),
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, c) {
          final slot = c.maxWidth / bars.length;
          return Column(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) {
                  final i = (d.localPosition.dx / slot)
                      .floor()
                      .clamp(0, bars.length - 1);
                  setState(() => _selected = i);
                },
                child: SizedBox(
                  key: const Key('incomeMonthBars'),
                  height: 120,
                  width: c.maxWidth,
                  child: CustomPaint(
                    painter: _MonthBarsPainter(
                      amounts: [for (final b in bars) b.amountDirams],
                      highlighted: [for (final b in bars) b.highlighted],
                      inProgress: [for (final b in bars) b.inProgress],
                      selected: _index,
                      normal: context.chartMonthBar,
                      strong: context.accent,
                      axis: context.hairline,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (var i = 0; i < bars.length; i++)
                    Expanded(
                      child: Semantics(
                        container: true,
                        label: s.incomeMonthBarSemantics(bars[i].month.year,
                            bars[i].month.month, bars[i].amountDirams,
                            inProgress: bars[i].inProgress),
                        excludeSemantics: true,
                        child: Text(
                          s.monthShort(bars[i].month.month),
                          key: Key('incomeMonthLabel-${bars[i].month}'),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: i == _index
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: bars[i].highlighted
                                  ? context.ink
                                  : context.inkSubtle),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        }),
      ],
    );
  }
}

class _MonthBarsPainter extends CustomPainter {
  _MonthBarsPainter({
    required this.amounts,
    required this.highlighted,
    required this.inProgress,
    required this.selected,
    required this.normal,
    required this.strong,
    required this.axis,
  });

  final List<int> amounts;
  final List<bool> highlighted;
  final List<bool> inProgress;
  final int selected;
  final Color normal;
  final Color strong;
  final Color axis;

  @override
  void paint(Canvas canvas, Size size) {
    final n = amounts.length;
    if (n == 0) return;
    final maxV = amounts.fold<int>(0, (m, a) => a > m ? a : m);
    final slot = size.width / n;
    final barW = slot * 0.5;
    final base = size.height - 1;
    canvas.drawLine(
        Offset(0, base),
        Offset(size.width, base),
        Paint()
          ..color = axis
          ..strokeWidth = 1);
    final usable = size.height - 8;
    for (var i = 0; i < n; i++) {
      final h = maxV == 0 ? 0.0 : usable * amounts[i] / maxV;
      final left = slot * i + (slot - barW) / 2;
      final color = highlighted[i] ? strong : normal;
      final height = amounts[i] > 0 ? (h < 3 ? 3.0 : h) : 0.0;
      if (inProgress[i]) {
        // Идущий месяц: сумма неполная. Реальная высота — сплошной заливкой,
        // а пунктирный контур минимальной высоты показывает, что столбец ещё
        // растёт, и не даёт ему выглядеть пустым.
        final outerH = height < _minInProgress ? _minInProgress : height;
        final outer = RRect.fromRectAndCorners(
          Rect.fromLTWH(left, base - outerH, barW, outerH),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        );
        if (height > 0) {
          canvas.drawRRect(
              RRect.fromRectAndCorners(
                Rect.fromLTWH(left, base - height, barW, height),
                topLeft: const Radius.circular(6),
                topRight: const Radius.circular(6),
              ),
              Paint()..color = color.withValues(alpha: 0.55));
        }
        _dashedRRect(canvas, outer, color);
        if (i == selected) {
          canvas.drawRRect(
              outer.inflate(1.5),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5
                ..color = strong);
        }
        continue;
      }
      if (height == 0) continue;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, base - height, barW, height),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      canvas.drawRRect(rect, Paint()..color = color);
      if (i == selected) {
        canvas.drawRRect(
            rect.inflate(1.5),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = strong);
      }
    }
  }

  /// Минимальная высота пунктирного контура идущего месяца.
  static const double _minInProgress = 26;

  /// Контур со штрихами 4 и промежутками 3 логических пикселя.
  void _dashedRRect(Canvas canvas, RRect rrect, Color color) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final end = d + 4 > metric.length ? metric.length : d + 4;
        canvas.drawPath(metric.extractPath(d, end), paint);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MonthBarsPainter old) =>
      old.amounts.join(',') != amounts.join(',') ||
      old.highlighted.join(',') != highlighted.join(',') ||
      old.inProgress.join(',') != inProgress.join(',') ||
      old.selected != selected ||
      old.normal != normal ||
      old.strong != strong ||
      old.axis != axis;
}
