import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/finance/charge_logic.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import 'payment_draft.dart';
import 'payment_status_screen.dart';
import 'payment_widgets.dart';

/// Оплата наличными: код кассира для начисления, адрес и часы кассы, затем заявка
/// «Ожидает внесения в кассу». Платёж засчитывается, когда кассир внесёт его.
class CashStepScreen extends StatefulWidget {
  const CashStepScreen({super.key, required this.appState, required this.draft});

  final AppState appState;
  final PaymentDraft draft;

  @override
  State<CashStepScreen> createState() => _CashStepScreenState();
}

class _CashStepScreenState extends State<CashStepScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _create() async {
    if (_busy) return;
    final s = L10n.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await widget.appState.payments.requestCash(
        widget.draft.charge,
        amountDirams: widget.draft.moneyDirams,
        points: widget.draft.points,
        idempotencyKey: widget.draft.idempotencyKey,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => PaymentStatusScreen(appState: widget.appState, payment: p),
      ));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = paymentErrorMessage(e, s);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final desk = widget.draft.settings.cashDesk;
    final code = demoCashCode(widget.draft.charge.id);
    return Scaffold(
      appBar: AppBar(title: Text(s.cashTitle)),
      bottomNavigationBar: LiniyaActionBar(children: [
        LiniyaButton(
          key: const Key('cashCreate'),
          label: s.cashCreateRequest,
          expanded: true,
          loading: _busy,
          onPressed: _create,
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ChargeHeader(widget.draft.charge),
          const SizedBox(height: 12),
          LiniyaCard(
            child: Column(
              children: [
                Text(s.cashCodeLabel,
                    style: TextStyle(
                        fontSize: LiniyaType.caption, color: context.inkSubtle)),
                const SizedBox(height: 6),
                Text(code,
                    key: const Key('cashCode'),
                    style: TextStyle(
                        fontSize: LiniyaType.kpi,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2,
                        color: context.ink)),
                const SizedBox(height: 6),
                Text(s.cashCodeHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: LiniyaType.caption + 1, color: context.inkSubtle)),
                const SizedBox(height: 8),
                LabeledRow(
                    label: s.amountLabel,
                    value: money(s, widget.draft.moneyDirams),
                    strong: true),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (desk != null)
            LiniyaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.cashDesk,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: LiniyaType.cardTitle,
                          color: context.ink)),
                  const SizedBox(height: 6),
                  LabeledRow(label: desk.branchName, value: desk.address),
                  LabeledRow(label: s.hoursLabel, value: desk.hours),
                ],
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
    );
  }
}
