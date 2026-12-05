import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../data/models/billing_models.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import 'payment_widgets.dart';
import 'receipt_screen.dart';

/// Итог платежа и его статус по цепочке «Создан → Центр принял → Сверен». Данные берутся
/// из [AppState.payments] и обновляются после каждого действия. В mock-режиме есть
/// демо-кнопка «Эмулировать подтверждение центром».
class PaymentStatusScreen extends StatefulWidget {
  const PaymentStatusScreen({super.key, required this.appState, required this.payment});

  final AppState appState;
  final ChargePayment payment;

  @override
  State<PaymentStatusScreen> createState() => _PaymentStatusScreenState();
}

class _PaymentStatusScreenState extends State<PaymentStatusScreen> {
  bool _busy = false;
  String? _error;

  ChargePayment get _current =>
      widget.appState.payments.paymentById(widget.payment.id) ?? widget.payment;

  Future<void> _emulate() async {
    if (_busy) return;
    final s = L10n.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.appState.payments.emulateCenterConfirmation(_current);
    } catch (e) {
      if (mounted) _error = paymentErrorMessage(e, s);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() => widget.appState.payments.refresh();

  void _openReceipt(PaymentReceipt r) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ReceiptScreen(receipt: r)));

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.statusScreenTitle)),
      bottomNavigationBar: LiniyaActionBar(children: [
        LiniyaButton(
          key: const Key('statusDone'),
          label: s.done,
          expanded: true,
          onPressed: () =>
              Navigator.of(context).popUntil((route) => route.isFirst),
        ),
      ]),
      body: ListenableBuilder(
        listenable: widget.appState.payments,
        builder: (context, _) => _content(context, s),
      ),
    );
  }

  Widget _content(BuildContext context, AppStrings s) {
    final p = _current;
    final svc = widget.appState.payments;
    final charge = svc.chargeById(p.chargeId);
    final receipt = svc.receiptForPayment(p);
    final title = switch (p.status) {
      PaymentStatus.awaitingCenter || PaymentStatus.awaitingCash => s.paymentCreatedTitle,
      PaymentStatus.accepted => s.paymentAcceptedTitle,
      PaymentStatus.reconciled => s.paymentReconciledTitle,
      PaymentStatus.rejected => s.paymentRejectedTitle,
      PaymentStatus.reversed => s.paymentReversedTitle,
    };
    final failed =
        p.status == PaymentStatus.rejected || p.status == PaymentStatus.reversed;
    final canEmulate = svc.canEmulateCenter &&
        (p.status.isPending || p.status == PaymentStatus.accepted);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          LiniyaCard(
            child: Column(
              children: [
                Icon(
                  failed ? Icons.error_outline : Icons.check_circle_outline,
                  size: 44,
                  color: failed
                      ? Theme.of(context).colorScheme.error
                      : context.accent,
                ),
                const SizedBox(height: 8),
                Text(title,
                    key: const Key('statusTitle'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: LiniyaType.sectionTitle,
                        fontWeight: FontWeight.w800,
                        color: context.ink)),
                const SizedBox(height: 6),
                PaymentStatusPill(p.status),
                const SizedBox(height: 4),
                Text(s.payMethodTitle(p.method),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: LiniyaType.caption, color: context.inkSubtle)),
              ],
            ),
          ),
          if (!failed) ...[
            const SizedBox(height: 12),
            _Timeline(status: p.status),
          ],
          const SizedBox(height: 12),
          LiniyaCard(
            child: Column(
              children: [
                LabeledRow(
                    label: s.month(p.period),
                    value: p.groupName.isEmpty ? s.groupFallback : p.groupName),
                LabeledRow(
                    label: s.summaryMoney, value: money(s, p.moneyDirams)),
                if (p.pointsDirams > 0)
                  LabeledRow(
                      label: s.summaryPoints, value: money(s, p.pointsDirams)),
                if (p.overpaymentDirams > 0)
                  LabeledRow(
                      label: s.overpaymentLine,
                      value: money(s, p.overpaymentDirams),
                      valueKey: const Key('paymentOverpay')),
                if (p.method == PayMethod.p2p) ...[
                  LabeledRow(label: s.txNumber, value: p.txNo),
                  LabeledRow(label: s.cardLast4Label, value: p.cardLast4),
                ],
                if (p.status == PaymentStatus.awaitingCash && p.cashCode.isNotEmpty)
                  LabeledRow(
                      label: s.cashCodeLabel,
                      value: p.cashCode,
                      valueKey: const Key('statusCashCode')),
                if (p.rejectReason.isNotEmpty)
                  LabeledRow(label: s.reasonLabel, value: p.rejectReason),
                if (p.reverseReason.isNotEmpty)
                  LabeledRow(label: s.reasonLabel, value: p.reverseReason),
              ],
            ),
          ),
          if (receipt != null || p.receiptNumber.isNotEmpty) ...[
            const SizedBox(height: 12),
            LiniyaCard(
              key: const Key('receiptInfo'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.receiptInfo,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: LiniyaType.cardTitle,
                          color: context.ink)),
                  const SizedBox(height: 4),
                  LabeledRow(
                      label: s.receiptNumberLabel,
                      value: receipt?.receiptNumber ?? p.receiptNumber,
                      valueKey: const Key('receiptNumberValue')),
                  if ((receipt?.cashierName ?? p.cashierName).isNotEmpty)
                    LabeledRow(
                        label: s.cashierLabel,
                        value: receipt?.cashierName ?? p.cashierName),
                  if ((receipt?.shiftLabel ?? p.shiftLabel).isNotEmpty)
                    LabeledRow(
                        label: s.shiftLabel,
                        value: receipt?.shiftLabel ?? p.shiftLabel),
                  if (receipt != null)
                    LabeledRow(
                        label: s.dateTimeLabel,
                        value: s.formatDateTime(receipt.paidAt)),
                  LabeledRow(
                      label: s.amountLabel,
                      value: money(s, p.totalDirams),
                      strong: true),
                  if (receipt != null) ...[
                    const SizedBox(height: 8),
                    LiniyaButton.secondary(
                      key: const Key('openReceipt'),
                      label: s.openReceipt,
                      icon: Icons.receipt_long_outlined,
                      expanded: true,
                      onPressed: () => _openReceipt(receipt),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (charge != null) ...[
            const SizedBox(height: 12),
            LiniyaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(s.chargeAfter,
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: LiniyaType.cardTitle,
                                color: context.ink)),
                      ),
                      ChargeStatusPill(charge.status),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ChargeLines(charge),
                ],
              ),
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          if (canEmulate) ...[
            const SizedBox(height: 16),
            Text(s.emulateConfirmHint,
                style: TextStyle(
                    fontSize: LiniyaType.caption, color: context.inkSubtle)),
            const SizedBox(height: 6),
            LiniyaButton.secondary(
              key: const Key('emulateConfirm'),
              label: s.emulateConfirm,
              icon: Icons.science_outlined,
              expanded: true,
              loading: _busy,
              onPressed: _emulate,
            ),
          ],
        ],
      ),
    );
  }
}

/// Три шага: создан, центр принял, сверен.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.status});

  final PaymentStatus status;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final reached = switch (status) {
      PaymentStatus.reconciled => 3,
      PaymentStatus.accepted => 2,
      _ => 1,
    };
    final labels = [s.stepCreated, s.stepCenter, s.stepReconciled];
    return LiniyaCard(
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            Expanded(
              child: Column(
                children: [
                  Icon(
                    i < reached
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: i < reached ? context.accent : context.inkSubtle,
                  ),
                  const SizedBox(height: 4),
                  Text(labels[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: LiniyaType.caption,
                          fontWeight:
                              i < reached ? FontWeight.w700 : FontWeight.w400,
                          color: i < reached ? context.ink : context.inkSubtle)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
