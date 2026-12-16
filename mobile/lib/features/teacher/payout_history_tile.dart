import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/salary/income_filter.dart';
import '../../core/salary/payout_history.dart';
import '../../data/models/salary_statement_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_income_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import 'income_charts/income_chart_colors.dart';
import '../../core/salary/income_chart_data.dart';
import 'payout_method_text.dart';
import 'salary_income_screen.dart';
import 'salary_statement_blocks.dart';

/// Строка «Истории выплат»: месяц, «начислено → к выплате → выплачено»,
/// способ получения и статус. Раскрывается (аккордеон) в разбивку месяца по
/// схемам, премии, аванс, штрафы и выплаты центра, с кнопкой «Открыть
/// ведомость месяца». Данные не меняются и не удаляются.
class PayoutHistoryTile extends StatefulWidget {
  const PayoutHistoryTile({
    super.key,
    required this.row,
    required this.appState,
    this.centerName,
  });

  final PayoutHistoryRow row;
  final AppState appState;

  /// Название центра; показывается, когда выбрано несколько центров.
  final String? centerName;

  @override
  State<PayoutHistoryTile> createState() => _PayoutHistoryTileState();
}

class _PayoutHistoryTileState extends State<PayoutHistoryTile> {
  bool _open = false;

  PayoutHistoryRow get _row => widget.row;

  /// Ключ строки: месяц, а при нескольких центрах ещё и центр.
  String _tag() => '${_row.year}-${_row.month}'
      '${widget.centerName == null ? '' : '-${_row.centerId}'}';

  (String, Color, Color)? _status(AppStrings s) {
    final st = _row.state;
    if (st == null) return null;
    return switch (st) {
      StatementState.awaiting => (
          s.historyStatusAwaiting,
          context.warningBg,
          context.warningFg
        ),
      StatementState.partial => (
          s.historyStatusPartial,
          context.warningBg,
          context.warningFg
        ),
      StatementState.paid => (
          s.historyStatusPaid,
          context.successBg,
          context.successFg
        ),
      StatementState.overdrawn => (
          s.statusOverdrawn,
          context.warningBg,
          context.warningFg
        ),
      StatementState.settled => (
          s.statusSettled,
          context.altSurface,
          context.inkSubtle
        ),
      StatementState.empty => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final status = _status(s);
    final monthTitle = '${s.monthLong(_row.month)} ${_row.year}';
    final accruedText = statementMoney(s, _row.accruedDirams);
    return LiniyaCard(
      key: Key('payoutMonth-${_tag()}'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            label: s.historyRowSemantics(
                monthTitle, accruedText, status?.$1 ?? ''),
            excludeSemantics: true,
            onTap: () => setState(() => _open = !_open),
            child: InkWell(
              key: Key('payoutToggle-${_tag()}'),
              borderRadius: BorderRadius.circular(LiniyaRadii.card),
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: _header(s, monthTitle, status),
              ),
            ),
          ),
          if (_open) _details(s),
        ],
      ),
    );
  }

  Widget _header(
      AppStrings s, String monthTitle, (String, Color, Color)? status) {
    final last = _row.lastPayout;
    final method = last == null
        ? (_row.payoutsKnown ? s.historyNotPaidYet : null)
        : '${last.paidAt.day} ${s.monthShort(last.paidAt.month)} · ${payoutMethodText(s, last)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.centerName == null
                    ? monthTitle
                    : '$monthTitle · ${widget.centerName}',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: context.ink),
              ),
            ),
            if (status != null)
              Container(
                key: Key('payoutStatus-${_tag()}'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: status.$2, borderRadius: BorderRadius.circular(20)),
                child: Text(status.$1,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: status.$3)),
              ),
            Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                color: context.inkSubtle),
          ],
        ),
        if (_row.scheme != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              s.historyAccruedByScheme(s.incomeSchemeFilterName(_row.scheme!)),
              style: TextStyle(fontSize: 12, color: context.inkSubtle),
            ),
          ),
        const SizedBox(height: 8),
        _flow(s),
        if (_row.scheme != null && _row.payoutsKnown)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${s.historyPaidLabel}: ${s.historyPaidWholeMonth}',
              key: Key('payoutWholeMonth-${_tag()}'),
              style: TextStyle(fontSize: 11, color: context.inkSubtle),
            ),
          ),
        if (method != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(method,
                style: TextStyle(fontSize: 13, color: context.inkSubtle)),
          ),
      ],
    );
  }

  /// «Начислено → К выплате → Выплачено»; без выплат (режим API) — только начислено.
  Widget _flow(AppStrings s) {
    Widget col(String label, int dirams, Color color) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: context.inkSubtle)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(statementMoney(s, dirams),
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: color,
                        fontFeatures: LiniyaType.tabular)),
              ),
            ],
          ),
        );
    Widget arrow() => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Icon(Icons.arrow_forward_rounded,
              size: 14, color: context.inkSubtle),
        );
    return Row(
      key: Key('payoutFlow-${_tag()}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        col(s.historyAccruedLabel, _row.accruedDirams, context.ink),
        if (_row.payoutsKnown) ...[
          arrow(),
          col(s.historyPayableLabel, _row.payableDirams, context.ink),
          arrow(),
          col(s.historyPaidLabel, _row.paidDirams, context.successFg),
        ],
      ],
    );
  }

  Widget _details(AppStrings s) {
    final st = _row.statement;
    final rows = <(String, int, Color?, Color?)>[
      for (final k in const [
        (IncomeScheme.fixed, IncomeSliceKind.fixed),
        (IncomeScheme.perhead, IncomeSliceKind.perhead),
        (IncomeScheme.revshare, IncomeSliceKind.revshare),
        (IncomeScheme.substitution, IncomeSliceKind.substitution),
        (IncomeScheme.other, IncomeSliceKind.other),
      ])
        if ((_row.bySchemes[k.$1] ?? 0) > 0)
          (
            s.incomeSliceName(k.$2),
            _row.bySchemes[k.$1]!,
            null,
            incomeSliceColor(context, k.$2)
          ),
    ];
    Widget line(String label, String value,
            {Color? color, Color? dot, bool bold = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              if (dot != null) ...[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                      color: dot, borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
                        color: bold ? context.ink : context.inkSubtle)),
              ),
              Text(value,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
                      color: color ?? context.ink,
                      fontFeatures: LiniyaType.tabular)),
            ],
          ),
        );

    return Container(
      key: Key('payoutDetails-${_tag()}'),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.hairline))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.historyBreakdownTitle,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: context.ink)),
          const SizedBox(height: 4),
          for (final r in rows) line(r.$1, statementMoney(s, r.$2), dot: r.$4),
          line(s.totalBonuses, signedMoney(s, st.bonusDirams),
              color: context.successFg),
          line(s.totalAdvance, signedMoney(s, -st.advanceDirams),
              color: context.dangerFg),
          line(s.totalPenalties, signedMoney(s, -st.penaltyDirams),
              color: st.penaltyDirams == 0 ? context.ink : context.dangerFg),
          Divider(height: 14, color: context.hairline),
          line(s.historyTotalToPay, statementMoney(s, st.payableDirams),
              color: context.successFg, bold: true),
          if (_row.payoutsKnown && st.payout.payouts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(s.centerPayouts,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: context.ink)),
            for (final p in st.payout.payouts)
              line(
                '${p.paidAt.day} ${s.monthShort(p.paidAt.month)} · ${payoutMethodText(s, p)}',
                statementMoney(s, p.amountDirams),
                color: context.successFg,
              ),
          ],
          const SizedBox(height: 10),
          LiniyaButton.secondary(
            key: Key('payoutOpenStatement-${_tag()}'),
            label: s.historyOpenStatement,
            icon: Icons.description_outlined,
            expanded: true,
            onPressed: () => pushInTab<void>(
              context,
              (_) => SalaryIncomeScreen(
                appState: widget.appState,
                year: _row.year,
                month: _row.month,
                centerId: _row.centerId,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
