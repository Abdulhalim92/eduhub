import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../data/models/billing_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import 'amount_step_screen.dart';
import 'payment_status_screen.dart';
import 'payment_widgets.dart';

/// Начисление за месяц: строки расчёта и история платежей по нему со статусами.
/// [canPay] — родитель платит деньгами и баллами; ученик только баллами ([pointsOnly]).
class ChargeDetailScreen extends StatelessWidget {
  const ChargeDetailScreen({
    super.key,
    required this.appState,
    required this.chargeId,
    this.canPay = true,
    this.pointsOnly = false,
  });

  final AppState appState;
  final int chargeId;
  final bool canPay;
  final bool pointsOnly;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.chargeDetails)),
      bottomNavigationBar: ListenableBuilder(
        listenable: appState.payments,
        builder: (context, _) {
          final charge = appState.payments.chargeById(chargeId);
          if (charge == null || !canPay || !charge.isOpen) {
            return const SizedBox.shrink();
          }
          return LiniyaActionBar(children: [
            LiniyaButton(
              key: Key('payCharge_${charge.id}'),
              label: pointsOnly ? s.payWithPointsAction : s.payAction,
              icon: pointsOnly ? Icons.stars_outlined : Icons.payments_outlined,
              expanded: true,
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AmountStepScreen(
                    appState: appState, charge: charge, pointsOnly: pointsOnly),
              )),
            ),
          ]);
        },
      ),
      body: ListenableBuilder(
        listenable: appState.payments,
        builder: (context, _) {
          final charge = appState.payments.chargeById(chargeId);
          if (charge == null) {
            return Padding(
                padding: const EdgeInsets.all(16),
                child: EmptyState(title: s.noChargesTitle));
          }
          final history = appState.payments.paymentsForCharge(chargeId)
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ChargeCard(charge: charge),
              const SizedBox(height: 16),
              Text(s.paymentHistory,
                  style: TextStyle(
                      fontSize: LiniyaType.sectionTitle,
                      fontWeight: FontWeight.w700,
                      color: context.ink)),
              const SizedBox(height: 8),
              if (history.isEmpty)
                EmptyState(title: s.noPaymentsTitle, hint: s.noPaymentsHint)
              else
                for (final p in history)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: PaymentTile(
                      payment: p,
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => PaymentStatusScreen(
                                  appState: appState, payment: p))),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

/// Строка платежа в истории: способ, сумма, дата и статус.
class PaymentTile extends StatelessWidget {
  const PaymentTile({super.key, required this.payment, this.onTap, this.showChild = false});

  final ChargePayment payment;
  final VoidCallback? onTap;
  final bool showChild;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final p = payment;
    final parts = [
      if (showChild && p.childName.isNotEmpty) p.childName,
      if (p.period.isNotEmpty) s.month(p.period),
      s.formatDateTime(p.createdAt),
    ];
    return LiniyaCard(
      key: Key('paymentTile_${p.id}'),
      onTap: onTap,
      child: Row(
        children: [
          Icon(payMethodIcon(p.method), color: context.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.payMethodShort(p.method),
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: context.ink)),
                Text(parts.join(' · '),
                    style: TextStyle(
                        fontSize: LiniyaType.caption, color: context.inkSubtle)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(money(s, p.totalDirams),
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: context.ink,
                      fontFeatures: LiniyaType.tabular)),
              const SizedBox(height: 4),
              PaymentStatusPill(p.status),
            ],
          ),
        ],
      ),
    );
  }
}
