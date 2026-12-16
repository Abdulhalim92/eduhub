import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../data/models/salary_statement_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import 'payout_method_screen.dart';
import 'salary_accruals_screen.dart';
import 'salary_payouts_screen.dart';
import 'salary_scheme_screen.dart';
import 'salary_statement_blocks.dart';

/// Герой мятной шапки ведомости месяца: сумма к выплате, разбивка и (если
/// удержано больше начисленного) пометка о долге. С [showTitle] сверху
/// «Ведомость · месяц»; во вкладке «Доходы» месяц уже на чипе периода, и
/// заголовок не повторяется.
class StatementHero extends StatelessWidget {
  const StatementHero(
      {super.key, required this.statement, this.showTitle = true});

  final SalaryStatement statement;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final st = statement;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Text(s.statementHeaderTitle(st.month, st.year),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.successFg)),
        Text(statementMoney(s, st.payableDirams),
            key: const Key('statementPayable'),
            style: TextStyle(
                fontSize: 36,
                height: 1.15,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
                color: context.successFg,
                fontFeatures: LiniyaType.tabular)),
        Text(
          s.payableBreakdown(
            accrued: statementMoney(s, st.accruedDirams),
            bonus: st.bonusDirams,
            advance: st.advanceDirams,
            penalty: st.penaltyDirams,
            money: (d) => statementMoney(s, d),
          ),
          style:
              TextStyle(fontSize: 13, height: 1.35, color: context.inkSubtle),
        ),
        if (st.overdrawnDirams > 0)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              s.overdrawnNote(statementMoney(s, st.netDirams),
                  statementMoney(s, st.overdrawnDirams)),
              key: const Key('statementOverdrawnNote'),
              style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: context.dangerFg),
            ),
          ),
      ],
    );
  }
}

/// Кнопки под ведомостью: схема, способ получения, история выплат (только для
/// текущего месяца, [showMainActions]) и начисления по урокам.
class StatementActionButtons extends StatelessWidget {
  const StatementActionButtons({
    super.key,
    required this.appState,
    this.showMainActions = true,
  });

  final AppState appState;
  final bool showMainActions;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showMainActions) ...[
          Row(
            children: [
              Expanded(
                child: LiniyaButton.secondary(
                  key: const Key('openScheme'),
                  label: s.schemeButton,
                  expanded: true,
                  onPressed: () => pushInTab<void>(
                      context, (_) => SalarySchemeScreen(appState: appState)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LiniyaButton.secondary(
                  key: const Key('openPayoutMethod'),
                  label: s.payoutMethodButton,
                  expanded: true,
                  onPressed: () => pushInTab<void>(
                      context, (_) => PayoutMethodScreen(appState: appState)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LiniyaButton.secondary(
            key: const Key('openPayoutHistory'),
            label: s.salaryHistoryTitle,
            icon: Icons.history_rounded,
            expanded: true,
            onPressed: () => pushInTab<void>(
                context, (_) => SalaryPayoutsScreen(appState: appState)),
          ),
          const SizedBox(height: 10),
        ],
        LiniyaButton.text(
          key: const Key('openAccrualsByLesson'),
          label: s.accrualsByLessonButton,
          expanded: true,
          onPressed: () => pushInTab<void>(
              context, (_) => SalaryAccrualsScreen(appState: appState)),
        ),
      ],
    );
  }
}
