import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../core/salary/payout_mask.dart';
import '../../core/salary/payout_status.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import 'payout_method_screen.dart';
import 'salary_income_screen.dart';
import 'salary_statement_blocks.dart';

/// Подпись способа выплаты: «на карту •• 4417», «наличными в центре»,
/// «банковским переводом». Полный номер никогда не показывается.
String payoutMethodText(AppStrings s, SalaryPayout p) {
  switch (p.channel) {
    case PayoutChannel.card:
      return s.payoutToCard(maskRequisites(p.requisites)).trim();
    case PayoutChannel.cashCenter:
      return s.payoutCashAtCenter;
    case PayoutChannel.bankTransfer:
      return s.payoutBank(maskRequisites(p.requisites)).trim();
  }
}

/// «История выплат»: выплаты центра по месяцам (сумма, дата, способ); строка
/// открывает ведомость за месяц. Записи не удаляются и не правятся.
class SalaryPayoutsScreen extends StatefulWidget {
  const SalaryPayoutsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<SalaryPayoutsScreen> createState() => _SalaryPayoutsScreenState();
}

class _SalaryPayoutsScreenState extends State<SalaryPayoutsScreen> {
  List<PayoutMonthEntry>? _entries;
  Object? _error;
  bool _unavailable = false;
  bool _loading = true;
  int _request = 0;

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
      _unavailable = false;
    });
    try {
      final list = await widget.appState.listTeacherPayouts();
      if (!mounted || ticket != _request) return;
      setState(() => _entries = groupPayoutsByMonth(list));
    } catch (e) {
      if (!mounted || ticket != _request) return;
      if (e is ApiException && e.isNotAvailable) {
        setState(() {
          _unavailable = true;
          _entries = const [];
        });
      } else {
        setState(() => _error = e);
      }
    } finally {
      if (mounted && ticket == _request) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.salaryHistoryTitle,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: _body(s)),
        ],
      ),
    );
  }

  Widget _body(AppStrings s) {
    final entries = _entries;
    if (_loading && entries == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (entries == null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            key: const Key('payoutsError'),
            card: false,
            scene: EmptyScene.wifiOff,
            title: formatUserError(_error ?? '', s),
            actionLabel: s.retry,
            onAction: _load,
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          StatementSectionHeading(title: s.centerPayouts),
          const SizedBox(height: 10),
          if (_unavailable)
            LiniyaRowCard(
              key: const Key('payoutsUnavailable'),
              title: s.payoutsUnavailable,
              leading: LiniyaIconBox(
                icon: Icons.cloud_off_outlined,
                background: context.altSurface,
                foreground: context.inkSubtle,
              ),
            )
          else if (entries.isEmpty)
            EmptyState(
              key: const Key('payoutsEmpty'),
              card: false,
              scene: EmptyScene.notebook,
              title: s.payoutsEmptyTitle,
              hint: s.payoutsEmptyHint,
            )
          else
            PaginatedSection<PayoutMonthEntry>(
              items: entries,
              itemBuilder: (context, e, _) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: LiniyaRowCard(
                  key: Key('payoutMonth-${e.year}-${e.month}'),
                  title: s.payoutRowTitle(e.month),
                  subtitle:
                      '${e.last.paidAt.day} ${s.monthShort(e.last.paidAt.month)} · ${payoutMethodText(s, e.last)}',
                  minHeight: 66,
                  leading: const LiniyaIconBox(
                      icon: Icons.account_balance_wallet_outlined),
                  trailing: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(statementMoney(s, e.amountDirams),
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: context.successFg,
                              fontFeatures: LiniyaType.tabular)),
                      Text(s.payoutPaidPill,
                          style: TextStyle(
                              fontSize: 11, color: context.inkSubtle)),
                    ],
                  ),
                  onTap: () => pushInTab<void>(
                    context,
                    (_) => SalaryIncomeScreen(
                      appState: widget.appState,
                      year: e.year,
                      month: e.month,
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(s.payoutsFootnote,
              style: TextStyle(
                  fontSize: 12, height: 1.4, color: context.inkSubtle)),
          const SizedBox(height: 12),
          LiniyaButton.secondary(
            key: const Key('payoutsOpenMethod'),
            label: s.payoutMethodsLink,
            expanded: true,
            onPressed: () => pushInTab<void>(
                context, (_) => PayoutMethodScreen(appState: widget.appState)),
          ),
        ],
      ),
    );
  }
}
