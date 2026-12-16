import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/salary/payout_status.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import '../../state/salary_statement_loader.dart';
import 'income_tab_view.dart';
import 'salary_statement_blocks.dart';
import 'statement_shared_parts.dart';

/// «Доходы»: ведомость преподавателя за месяц (CTR-PAY-030): итог к выплате,
/// статус месяца, начислено по схемам, ручные записи центра и таблица итога.
/// Без [year] и [month] показывает текущий месяц; из «Истории выплат» открывается
/// ведомость прошлого месяца ([centerId] — центр строки истории; без него —
/// текущий центр). Все деньги — целые дирамы. Центр выплачивает зарплату в
/// конце месяца: на экране завершения урока денег нет.
///
/// С [asTab] экран служит корнем вкладки «Доходы»: без кнопки «назад», с
/// календарём, колокольчиком и аватаром в шапке, фильтрами по периоду, центру,
/// группе и схеме и диаграммами (см. [IncomeTabView]).
class SalaryIncomeScreen extends StatelessWidget {
  const SalaryIncomeScreen({
    super.key,
    required this.appState,
    this.year,
    this.month,
    this.centerId,
    this.asTab = false,
    this.shell,
  });

  final AppState appState;
  final int? year;
  final int? month;
  final int? centerId;
  final bool asTab;
  final TabbedShellController? shell;

  @override
  Widget build(BuildContext context) {
    if (asTab) return IncomeTabView(appState: appState, shell: shell);
    return _StatementMonthScreen(
      appState: appState,
      year: year,
      month: month,
      centerId: centerId,
    );
  }
}

/// Ведомость одного месяца с кнопкой «назад» (не вкладка).
class _StatementMonthScreen extends StatefulWidget {
  const _StatementMonthScreen({
    required this.appState,
    this.year,
    this.month,
    this.centerId,
  });

  final AppState appState;
  final int? year;
  final int? month;
  final int? centerId;

  @override
  State<_StatementMonthScreen> createState() => _SalaryIncomeScreenState();
}

class _SalaryIncomeScreenState extends State<_StatementMonthScreen> {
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
          year: _year, month: _month, centerId: widget.centerId);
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
            extra:
                data == null ? null : StatementHero(statement: data.statement),
          ),
          Expanded(child: _body(s, data)),
        ],
      ),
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
          StatementActionButtons(
              appState: widget.appState, showMainActions: _isCurrent),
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
