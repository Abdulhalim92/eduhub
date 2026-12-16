import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/money/dirams.dart';
import '../../core/salary/payout_status.dart';
import '../../data/models/salary_statement_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';

String statementMoney(AppStrings s, int dirams) =>
    Dirams.format(dirams, currencyLabel: s.somoniShort);

/// Сумма со знаком для строк ведомости: «+100 с.», «−300 с.».
String signedMoney(AppStrings s, int dirams) {
  final abs = statementMoney(s, dirams.abs());
  if (dirams > 0) return '+$abs';
  if (dirams < 0) return '−$abs';
  return abs;
}

/// Заголовок блока: слева название 17/800, справа серая подпись или сумма.
class StatementSectionHeading extends StatelessWidget {
  const StatementSectionHeading(
      {super.key, required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: context.ink)),
            ),
          ),
          if (trailing != null)
            Text(trailing!,
                style: TextStyle(fontSize: 13, color: context.inkSubtle)),
        ],
      ),
    );
  }
}

/// Плашка статуса месяца: «Ожидает выплаты» / «Выплачено частично» / «Выплачено».
class StatementStatusBanner extends StatelessWidget {
  const StatementStatusBanner({super.key, required this.statement});

  final SalaryStatement statement;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final p = statement.payout;
    final (String title, String hint, Color bg, Color fg, IconData icon) =
        switch (statement.state) {
      StatementState.empty => (
          s.statusNoAccruals,
          s.statusNoAccrualsHint,
          context.altSurface,
          context.inkSubtle,
          Icons.remove_circle_outline,
        ),
      StatementState.overdrawn => (
          s.statusOverdrawn,
          s.statusOverdrawnHint(statementMoney(s, statement.overdrawnDirams)),
          context.warningBg,
          context.warningFg,
          Icons.error_outline_rounded,
        ),
      StatementState.settled => (
          s.statusSettled,
          s.statusSettledHint,
          context.altSurface,
          context.inkSubtle,
          Icons.balance_rounded,
        ),
      StatementState.awaiting => (
          s.statusAwaiting,
          s.statusAwaitingHint,
          context.warningBg,
          context.warningFg,
          Icons.schedule_rounded,
        ),
      StatementState.partial => (
          s.statusPartial,
          s.statusPartialHint(
              statementMoney(s, p.paid), statementMoney(s, p.remaining)),
          context.warningBg,
          context.warningFg,
          Icons.timelapse_rounded,
        ),
      StatementState.paid => (
          s.statusPaid,
          p.last == null ? '' : s.statusPaidHint(s.formatDate(p.last!.paidAt)),
          context.successBg,
          context.successFg,
          Icons.check_circle_outline_rounded,
        ),
    };
    return Container(
      key: const Key('statementStatus'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, size: 22, color: fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w800, color: fg)),
                if (hint.isNotEmpty)
                  Text(hint,
                      style: TextStyle(fontSize: 13, height: 1.35, color: fg)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

IconData _schemeIcon(String type) => switch (type) {
      'fixed' => Icons.account_balance_wallet_outlined,
      'perhead' => Icons.groups_2_outlined,
      'revshare' => Icons.emoji_events_outlined,
      _ => Icons.payments_outlined,
    };

/// Расчёт строки схемы: «6 уроков × 96 с.», «38 посещений × 15 с.», «35% · 4 урока».
String schemeLineCalc(AppStrings s, SchemeLine l) {
  switch (l.schemeType) {
    case 'fixed':
      return l.unitDirams == null
          ? s.calcLessonsOnly(l.lessons)
          : s.calcFixed(l.lessons, statementMoney(s, l.unitDirams!));
    case 'perhead':
      return (l.visits == null || l.unitDirams == null)
          ? s.calcLessonsOnly(l.lessons)
          : s.calcVisits(l.visits!, statementMoney(s, l.unitDirams!));
    case 'revshare':
      return l.percent == null
          ? s.calcLessonsOnly(l.lessons)
          : s.calcRevShare(l.percent!, l.lessons);
    default:
      return s.calcLessonsOnly(l.lessons);
  }
}

/// «Начислено по схемам»: по строке на пару «схема + группа».
class StatementSchemeSection extends StatelessWidget {
  const StatementSchemeSection({super.key, required this.statement});

  final SalaryStatement statement;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatementSectionHeading(
            title: s.accruedBySchemes,
            trailing: statementMoney(s, statement.accruedDirams)),
        const SizedBox(height: 10),
        if (statement.lines.isEmpty)
          LiniyaRowCard(
            key: const Key('statementNoAccruals'),
            title: s.noAccrualsTitle,
            subtitle: s.noAccrualsHint,
            leading: LiniyaIconBox(
              icon: Icons.hourglass_empty_rounded,
              background: context.altSurface,
              foreground: context.inkSubtle,
            ),
          )
        else
          for (final l in statement.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: LiniyaRowCard(
                key: Key('schemeLine-${l.schemeType}-${l.groupName}'),
                title: s.schemeTitle(l.schemeType),
                subtitle: [
                  l.groupName,
                  schemeLineCalc(s, l),
                  if (l.substitutions > 0) s.inclSubstitutions(l.substitutions),
                ].where((e) => e.isNotEmpty).join(' · '),
                leading: LiniyaIconBox(icon: _schemeIcon(l.schemeType)),
                trailing: _Amount(
                    text: statementMoney(s, l.amountDirams),
                    color: context.successFg),
              ),
            ),
      ],
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: color,
          fontFeatures: LiniyaType.tabular,
        ),
      );
}

/// «Ручные записи центра»: премия, аванс, штраф с датой и причиной.
class StatementAdjustmentsSection extends StatelessWidget {
  const StatementAdjustmentsSection({
    super.key,
    required this.statement,
    this.unavailable = false,
    this.showNoPenaltiesNote = true,
  });

  final SalaryStatement statement;

  /// Режим API: сервер ручных записей не отдаёт.
  final bool unavailable;

  /// Строка «Штрафов нет» привязана к одному месяцу; для периода её скрывают.
  final bool showNoPenaltiesNote;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final items = statement.adjustments;
    final hasPenalty = items.any((a) => a.kind == AdjustmentKind.penalty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatementSectionHeading(title: s.manualRecords, trailing: s.withReason),
        const SizedBox(height: 10),
        if (unavailable)
          LiniyaRowCard(
            key: const Key('adjustmentsUnavailable'),
            title: s.adjustmentsUnavailable,
            leading: LiniyaIconBox(
              icon: Icons.cloud_off_outlined,
              background: context.altSurface,
              foreground: context.inkSubtle,
            ),
          )
        else ...[
          if (items.isEmpty)
            LiniyaRowCard(
              key: const Key('noManualRecords'),
              title: s.noManualRecordsTitle,
              subtitle: s.noManualRecordsSub,
              leading: LiniyaIconBox(
                icon: Icons.check_rounded,
                background: context.altSurface,
                foreground: context.inkSubtle,
              ),
            ),
          for (final a in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: LiniyaRowCard(
                key: Key('adjustment-${a.id}'),
                title: s.adjustmentTitle(a.kind.apiValue),
                subtitle:
                    '${a.date.day} ${s.monthShort(a.date.month)} · ${a.reason}',
                leading: LiniyaIconBox(
                  icon: switch (a.kind) {
                    AdjustmentKind.bonus => Icons.star_outline_rounded,
                    AdjustmentKind.advance =>
                      Icons.account_balance_wallet_outlined,
                    AdjustmentKind.penalty => Icons.gavel_rounded,
                  },
                  background:
                      a.kind == AdjustmentKind.bonus ? null : context.dangerBg,
                  foreground:
                      a.kind == AdjustmentKind.bonus ? null : context.dangerFg,
                ),
                trailing: _Amount(
                  text: signedMoney(s, a.signedDirams),
                  color: a.kind == AdjustmentKind.bonus
                      ? context.successFg
                      : context.dangerFg,
                ),
              ),
            ),
          if (showNoPenaltiesNote && items.isNotEmpty && !hasPenalty)
            LiniyaRowCard(
              key: const Key('noPenalties'),
              title: s.noPenaltiesTitle,
              subtitle: s.noPenaltiesSub(statement.month),
              minHeight: 56,
              leading: LiniyaIconBox(
                icon: Icons.check_rounded,
                background: context.altSurface,
                foreground: context.inkSubtle,
              ),
            ),
        ],
      ],
    );
  }
}

/// Таблица «Итог за месяц»: начислено, премии, аванс, штрафы, итого к выплате.
class StatementTotalsTable extends StatelessWidget {
  const StatementTotalsTable({super.key, required this.statement});

  final SalaryStatement statement;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final st = statement;
    final p = st.payout;
    final rows = <(String, String, Color)>[
      (s.totalAccrued, statementMoney(s, st.accruedDirams), context.ink),
      (s.totalBonuses, signedMoney(s, st.bonusDirams), context.successFg),
      (s.totalAdvance, signedMoney(s, -st.advanceDirams), context.dangerFg),
      (
        s.totalPenalties,
        signedMoney(s, -st.penaltyDirams),
        st.penaltyDirams == 0 ? context.ink : context.dangerFg
      ),
      // Удержано больше начисленного: итог по строкам отрицателен, к выплате 0.
      if (st.netDirams < 0)
        (
          s.overdrawnRow,
          signedMoney(s, st.netDirams),
          context.dangerFg,
        ),
      if (p.paid > 0) (s.totalPaid, statementMoney(s, p.paid), context.ink),
      if (p.state == PayoutState.partial)
        (s.totalToPay, statementMoney(s, p.remaining), context.warningFg),
    ];
    return LiniyaCard(
      key: const Key('statementTotals'),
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
                  child: Text(
                      st.netDirams < 0
                          ? s.statementPayableTitle(st.month)
                          : s.statementTotalTitle(st.month),
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: context.ink)),
                ),
                // В шапке и в таблице одно число: к выплате (не меньше нуля).
                Text(statementMoney(s, st.payableDirams),
                    key: const Key('statementNet'),
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: context.successFg,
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
