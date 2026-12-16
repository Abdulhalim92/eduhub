import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/salary/income_chart_data.dart';

/// Цвет сегмента кольца: только токены диаграмм темы (светлая и тёмная тема).
Color incomeSliceColor(BuildContext context, IncomeSliceKind kind) =>
    switch (kind) {
      IncomeSliceKind.fixed => context.chartFixed,
      IncomeSliceKind.perhead => context.chartPerHead,
      IncomeSliceKind.revshare => context.chartRevShare,
      IncomeSliceKind.substitution => context.chartSubstitution,
      IncomeSliceKind.other => context.chartOther,
      IncomeSliceKind.bonus => context.chartBonus,
    };
