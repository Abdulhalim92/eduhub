import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import '../payments/charge_detail_screen.dart';
import '../payments/payment_widgets.dart';

/// Начисления ученика по месяцам и группам. Деньги вносит родитель (BR-036), ученик видит
/// статус и может оплатить часть баллами (CTR-FIN-030). Две группы дают два отдельных счёта.
class StudentChargesScreen extends StatefulWidget {
  const StudentChargesScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<StudentChargesScreen> createState() => _StudentChargesScreenState();
}

class _StudentChargesScreenState extends State<StudentChargesScreen> {
  bool _onlyOpen = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    widget.appState.payments.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final svc = widget.appState.payments;
    return Scaffold(
      appBar: AppBar(title: Text(s.chargesTitle)),
      body: ListenableBuilder(
        listenable: svc,
        builder: (context, _) {
          final all = svc.charges;
          final shown = [
            for (final c in all)
              if (!_onlyOpen || c.isOpen) c,
          ];
          final page = clampPage(_page, pageCount(shown.length, kPageSize));
          final span = pageSpan(page, shown.length, kPageSize);
          final rows = shown.isEmpty
              ? const []
              : shown.sublist(span.from - 1, span.to);
          return RefreshIndicator(
            onRefresh: svc.refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                LiniyaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.toPay,
                          style: TextStyle(
                              fontSize: LiniyaType.caption + 1,
                              color: context.inkSubtle)),
                      Text(money(s, svc.remainingTotal),
                          style: TextStyle(
                              fontSize: LiniyaType.kpi,
                              fontWeight: FontWeight.w800,
                              color: context.ink,
                              fontFeatures: LiniyaType.tabular)),
                      const SizedBox(height: 4),
                      Text(s.studentIsPaidByParent,
                          style: TextStyle(
                              fontSize: LiniyaType.caption,
                              color: context.inkSubtle)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ChoiceChip(
                      label: Text(s.all),
                      selected: !_onlyOpen,
                      onSelected: (_) => setState(() {
                        _onlyOpen = false;
                        _page = 1;
                      }),
                    ),
                    ChoiceChip(
                      key: const Key('studentFilterOpen'),
                      label: Text(s.toPay),
                      selected: _onlyOpen,
                      onSelected: (_) => setState(() {
                        _onlyOpen = true;
                        _page = 1;
                      }),
                    ),
                    if (_onlyOpen)
                      TextButton(
                        onPressed: () => setState(() {
                          _onlyOpen = false;
                          _page = 1;
                        }),
                        child: Text(s.resetFilters),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (svc.error != null && !svc.loaded)
                  EmptyState(
                    title: formatUserError(svc.error!, s),
                    scene: EmptyScene.wifiOff,
                    actionLabel: s.retry,
                    onAction: svc.refresh,
                  )
                else if (svc.loading && !svc.loaded)
                  const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()))
                else if (shown.isEmpty)
                  EmptyState(
                      title: s.noChargesTitle,
                      hint: s.noChargesHint,
                      scene: EmptyScene.checklist)
                else ...[
                  for (final c in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ChargeCard(
                        charge: c,
                        showChild: false,
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => ChargeDetailScreen(
                                    appState: widget.appState,
                                    chargeId: c.id,
                                    pointsOnly: true))),
                      ),
                    ),
                  Paginator(
                    page: page,
                    total: shown.length,
                    pageSize: kPageSize,
                    onPageChanged: (p) => setState(() => _page = p),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
