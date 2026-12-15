import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/salary/payout_status.dart';
import '../../data/models/salary_statement_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import '../../state/salary_statement_loader.dart';
import 'payout_method_screen.dart';
import 'salary_accruals_screen.dart';
import 'salary_scheme_screen.dart';
import 'salary_statement_blocks.dart';

/// «Доходы»: ведомость преподавателя за месяц (CTR-PAY-030): итог к выплате,
/// статус месяца, начислено по схемам, ручные записи центра и таблица итога.
/// Без [year] и [month] показывает текущий месяц; из «Истории выплат» открывается
/// ведомость прошлого месяца. Все деньги — целые дирамы. Центр выплачивает
/// зарплату в конце месяца: на экране завершения урока денег нет.
class SalaryIncomeScreen extends StatefulWidget {
  const SalaryIncomeScreen({
    super.key,
    required this.appState,
    this.year,
    this.month,
  });

  final AppState appState;
  final int? year;
  final int? month;

  @override
  State<SalaryIncomeScreen> createState() => _SalaryIncomeScreenState();
}

class _SalaryIncomeScreenState extends State<SalaryIncomeScreen> {
  SalaryStatementData? _data;
  Object? _error;
  bool _loading = true;
  bool _busy = false;
  int _request = 0;

  late final int _year = widget.year ?? DateTime.now().year;
  late final int _month = widget.month ?? DateTime.now().month;
  bool get _isCurrent => widget.year == null && widget.month == null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ticket = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await loadSalaryStatement(widget.appState,
          year: _year, month: _month);
      if (!mounted || ticket != _request) return;
      setState(() => _data = data);
    } catch (e) {
      if (!mounted || ticket != _request) return;
      setState(() => _error = e);
    } finally {
      if (mounted && ticket == _request) setState(() => _loading = false);
    }
  }

  Future<void> _simulatePayout(SalaryStatementData data) async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await widget.appState.emulateTeacherPayout(
        periodLabel: payoutPeriodLabel(_year, _month),
        amountDirams: data.statement.payableDirams,
      );
      await _load();
      messenger.showSnackBar(SnackBar(content: Text(s.demoPayoutDone)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final data = _data;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: _isCurrent ? s.incomeTitle : s.statementArchiveTitle,
            subtitle: _isCurrent
                ? s.incomeHeaderSub(_month, _year)
                : s.statementArchiveSub(_month, _year),
            onBack: () => Navigator.of(context).maybePop(),
            extra: data == null ? null : _hero(s, data.statement),
          ),
          Expanded(child: _body(s, data)),
        ],
      ),
    );
  }

  Widget _hero(AppStrings s, SalaryStatement st) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.statementHeaderTitle(_month, _year),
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

  Widget _body(AppStrings s, SalaryStatementData? data) {
    if (_loading && data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (data == null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            key: const Key('statementError'),
            card: false,
            scene: EmptyScene.wifiOff,
            title: formatUserError(_error ?? '', s),
            actionLabel: s.retry,
            onAction: _load,
          ),
        ),
      );
    }
    final st = data.statement;
    final canSimulate = widget.appState.mode == DataMode.mock &&
        _isCurrent &&
        st.payableDirams > 0 &&
        st.payout.state != PayoutState.paid;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          StatementStatusBanner(statement: st),
          const SizedBox(height: 12),
          StatementSchemeSection(statement: st),
          const SizedBox(height: 6),
          StatementAdjustmentsSection(
              statement: st, unavailable: data.adjustmentsUnavailable),
          const SizedBox(height: 16),
          StatementTotalsTable(statement: st),
          const SizedBox(height: 16),
          if (_isCurrent) ...[
            Row(
              children: [
                Expanded(
                  child: LiniyaButton.secondary(
                    key: const Key('openScheme'),
                    label: s.schemeButton,
                    expanded: true,
                    onPressed: () => pushInTab<void>(context,
                        (_) => SalarySchemeScreen(appState: widget.appState)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: LiniyaButton.secondary(
                    key: const Key('openPayoutMethod'),
                    label: s.payoutMethodButton,
                    expanded: true,
                    onPressed: () => pushInTab<void>(context,
                        (_) => PayoutMethodScreen(appState: widget.appState)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          LiniyaButton.text(
            key: const Key('openAccrualsByLesson'),
            label: s.accrualsByLessonButton,
            expanded: true,
            onPressed: () => pushInTab<void>(context,
                (_) => SalaryAccrualsScreen(appState: widget.appState)),
          ),
          if (canSimulate) ...[
            const SizedBox(height: 4),
            LiniyaButton.text(
              key: const Key('emulatePayout'),
              label: s.demoPayoutButton,
              icon: Icons.science_outlined,
              expanded: true,
              onPressed: _busy ? null : () => _simulatePayout(data),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            st.payout.payouts.isNotEmpty && !_isCurrent
                ? s.statementImmutable
                : s.statementFootnote,
            style:
                TextStyle(fontSize: 12, height: 1.4, color: context.inkSubtle),
          ),
        ],
      ),
    );
  }
}
