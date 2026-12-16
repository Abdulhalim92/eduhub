import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_income_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/income_view_model.dart';
import 'salary_statement_blocks.dart';

/// Герой шапки для периода и режима «только начисления»: сумма и разбивка.
/// Название («Итоги за период» или «Начислено за период») стоит в подзаголовке
/// шапки, период — на чипе, поэтому здесь они не повторяются. Статуса выплаты
/// и «к выплате» здесь нет: они имеют смысл только для одного месяца одного
/// центра.
class IncomePeriodHero extends StatelessWidget {
  const IncomePeriodHero({super.key, required this.model});

  final IncomeViewModel model;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final sum = model.summary;
    final accrualsOnly = model.mode == IncomeViewMode.accrualsOnly;
    final amount = sum.totalDirams ?? sum.accruedDirams;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(statementMoney(s, amount),
            key: const Key('incomeHeroAmount'),
            style: TextStyle(
                fontSize: 36,
                height: 1.15,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
                color: amount < 0 ? context.dangerFg : context.successFg,
                fontFeatures: LiniyaType.tabular)),
        Text(
          accrualsOnly
              ? s.incomeLessonsInPeriod(sum.lessons)
              : s.payableBreakdown(
                  accrued: statementMoney(s, sum.accruedDirams),
                  bonus: sum.bonusDirams,
                  advance: sum.advanceDirams,
                  penalty: sum.penaltyDirams,
                  money: (d) => statementMoney(s, d),
                ),
          style:
              TextStyle(fontSize: 13, height: 1.35, color: context.inkSubtle),
        ),
      ],
    );
  }
}

/// Таблица «Итого за период»: начислено, премии, аванс, штрафы, итог.
class IncomePeriodTotalsTable extends StatelessWidget {
  const IncomePeriodTotalsTable({super.key, required this.model});

  final IncomeViewModel model;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final sum = model.summary;
    final total = sum.totalDirams ?? sum.accruedDirams;
    final rows = <(String, String, Color)>[
      (s.totalAccrued, statementMoney(s, sum.accruedDirams), context.ink),
      (s.totalBonuses, signedMoney(s, sum.bonusDirams), context.successFg),
      (s.totalAdvance, signedMoney(s, -sum.advanceDirams), context.dangerFg),
      (
        s.totalPenalties,
        signedMoney(s, -sum.penaltyDirams),
        sum.penaltyDirams == 0 ? context.ink : context.dangerFg
      ),
    ];
    return LiniyaCard(
      key: const Key('incomePeriodTotals'),
      padding: EdgeInsets.zero,
      radius: 20,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: context.successBg.withValues(alpha: 0.6),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(19)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(s.incomePeriodTotalRow,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: context.ink)),
                ),
                Text(statementMoney(s, total),
                    key: const Key('incomePeriodTotal'),
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: total < 0 ? context.dangerFg : context.successFg,
                        fontFeatures: LiniyaType.tabular)),
              ],
            ),
          ),
          for (final r in rows)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: context.hairline)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(r.$1,
                        style:
                            TextStyle(fontSize: 14, color: context.inkSubtle)),
                  ),
                  Text(r.$2,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: r.$3,
                          fontFeatures: LiniyaType.tabular)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Вместо «Итого к выплате» при фильтре по группе или схеме.
class IncomeAccrualOnlyNote extends StatelessWidget {
  const IncomeAccrualOnlyNote({super.key});

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return LiniyaRowCard(
      key: const Key('incomeAccrualOnlyNote'),
      title: s.incomeAccrualOnlyTitle,
      subtitle: s.incomeAccrualOnlyNote,
      leading: LiniyaIconBox(
        icon: Icons.info_outline_rounded,
        background: context.altSurface,
        foreground: context.inkSubtle,
      ),
    );
  }
}
