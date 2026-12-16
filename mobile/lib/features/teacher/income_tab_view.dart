import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/salary/payout_status.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../l10n/teacher_income_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import '../../state/income_controller.dart';
import '../../state/income_view_model.dart';
import 'income_charts/income_analytics_section.dart';
import 'income_filter_bar.dart';
import 'income_period_parts.dart';
import 'salary_statement_blocks.dart';
import 'statement_shared_parts.dart';
import 'teacher_header_parts.dart';

/// Вкладка «Доходы»: шапка с итогом, панель фильтров (период, центр, группа,
/// схема), ведомость или итоги периода и блок «Аналитика».
///
/// Что показывать, решает фильтр ([IncomeViewMode]): статус выплаты и «к
/// выплате» есть только у одного месяца одного центра; группа и схема влияют
/// только на начисления.
class IncomeTabView extends StatefulWidget {
  const IncomeTabView({super.key, required this.appState, this.shell});

  final AppState appState;
  final TabbedShellController? shell;

  @override
  State<IncomeTabView> createState() => _IncomeTabViewState();
}

class _IncomeTabViewState extends State<IncomeTabView> {
  late final IncomeController _c = IncomeController(widget.appState);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _c.load();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool get _ready => !_c.isStale && _c.data != null;

  Future<void> _simulatePayout(IncomeViewModel m) async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final p = m.filter.period;
    setState(() => _busy = true);
    try {
      await widget.appState.emulateTeacherPayout(
        periodLabel: payoutPeriodLabel(p.start.year, p.start.month),
        amountDirams: m.statement.payableDirams,
      );
      await _c.load();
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
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final model =
            _ready ? IncomeViewModel.build(_c.filter, _c.data!) : null;
        final f = _c.filter;
        return Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LiniyaMintHeader(
                title: s.incomeTitle,
                // Период уже на чипе: подзаголовок называет только вид сводки.
                subtitle: f.isStatementView
                    ? s.statementArchiveTitle
                    : f.accrualOnly
                        ? s.incomeAccruedForPeriod
                        : s.incomePeriodTotals,
                actions: [
                  TeacherHeaderActions(
                      appState: widget.appState, shell: widget.shell),
                ],
                extra: model == null ? null : _hero(model),
              ),
              IncomeFilterBar(controller: _c),
              Expanded(child: _body(s, model)),
            ],
          ),
        );
      },
    );
  }

  Widget _hero(IncomeViewModel m) => m.mode == IncomeViewMode.statement
      ? StatementHero(statement: m.statement, showTitle: false)
      : IncomePeriodHero(model: m);

  Widget _body(AppStrings s, IncomeViewModel? model) {
    if (model == null) {
      if (_c.error != null && !_c.loading) {
        return Center(
          child: SingleChildScrollView(
            child: EmptyState(
              key: const Key('statementError'),
              card: false,
              scene: EmptyScene.wifiOff,
              title: formatUserError(_c.error!, s),
              actionLabel: s.retry,
              onAction: _c.load,
            ),
          ),
        );
      }
      return const Center(child: CircularProgressIndicator());
    }
    final data = model.data;
    final st = model.statement;
    final now = _c.now;
    final isCurrentMonth = model.mode == IncomeViewMode.statement &&
        model.filter.period.start.year == now.year &&
        model.filter.period.start.month == now.month;
    final canSimulate = widget.appState.mode == DataMode.mock &&
        isCurrentMonth &&
        st.payableDirams > 0 &&
        st.payout.state != PayoutState.paid;

    final children = <Widget>[];
    switch (model.mode) {
      case IncomeViewMode.statement:
        children
          ..add(StatementStatusBanner(statement: st))
          ..add(const SizedBox(height: 12))
          ..add(StatementSchemeSection(statement: st))
          ..add(const SizedBox(height: 6))
          ..add(StatementAdjustmentsSection(
              statement: st, unavailable: data.adjustmentsUnavailable))
          ..add(const SizedBox(height: 16))
          ..add(StatementTotalsTable(statement: st));
      case IncomeViewMode.period:
        children
          ..add(StatementSchemeSection(statement: st))
          ..add(const SizedBox(height: 6))
          ..add(StatementAdjustmentsSection(
              statement: st,
              unavailable: data.adjustmentsUnavailable,
              showNoPenaltiesNote: false))
          ..add(const SizedBox(height: 16))
          ..add(IncomePeriodTotalsTable(model: model));
      case IncomeViewMode.accrualsOnly:
        children
          ..add(StatementSchemeSection(statement: st))
          ..add(const SizedBox(height: 16))
          ..add(const IncomeAccrualOnlyNote());
    }
    children
      ..add(const SizedBox(height: 16))
      ..add(IncomeAnalyticsSection(
        model: model,
        now: now,
        centerNames: {for (final c in _c.centers) c.tenantId: c.tenantName},
        allCentersSelected: _c.allCentersSelected,
      ))
      ..add(const SizedBox(height: 16))
      ..add(StatementActionButtons(appState: widget.appState));
    if (canSimulate) {
      children
        ..add(const SizedBox(height: 4))
        ..add(LiniyaButton.text(
          key: const Key('emulatePayout'),
          label: s.demoPayoutButton,
          icon: Icons.science_outlined,
          expanded: true,
          onPressed: _busy ? null : () => _simulatePayout(model),
        ));
    }
    children
      ..add(const SizedBox(height: 12))
      ..add(Text(
        model.mode == IncomeViewMode.statement &&
                st.payout.payouts.isNotEmpty &&
                !isCurrentMonth
            ? s.statementImmutable
            : s.statementFootnote,
        style: TextStyle(fontSize: 12, height: 1.4, color: context.inkSubtle),
      ));

    return Column(
      children: [
        if (_c.loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _c.load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}
