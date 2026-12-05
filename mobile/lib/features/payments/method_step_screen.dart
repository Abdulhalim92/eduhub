import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../data/models/billing_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import 'card_checkout_screen.dart';
import 'cash_step_screen.dart';
import 'payment_draft.dart';
import 'payment_widgets.dart';
import 'transfer_step_screen.dart';

/// Шаг 3 оплаты: способ приёма. Показываются только способы, которые включил центр
/// (CTR-FIN-060). Платформа деньги не принимает (BR-026).
class MethodStepScreen extends StatelessWidget {
  const MethodStepScreen({super.key, required this.appState, required this.draft});

  final AppState appState;
  final PaymentDraft draft;

  static const _order = [PayMethod.card, PayMethod.p2p, PayMethod.cash];

  void _open(BuildContext context, PayMethod m) {
    final next = switch (m) {
      PayMethod.card => CardCheckoutScreen(appState: appState, draft: draft),
      PayMethod.p2p => TransferStepScreen(appState: appState, draft: draft),
      _ => CashStepScreen(appState: appState, draft: draft),
    };
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => next));
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final methods = [
      for (final m in _order)
        if (draft.settings.isEnabled(m)) m,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.methodTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ChargeHeader(draft.charge),
          const SizedBox(height: 8),
          Text(s.methodSubtitle,
              style: TextStyle(
                  fontSize: LiniyaType.caption + 1, color: context.inkSubtle)),
          const SizedBox(height: 12),
          LiniyaCard(
            child: Column(
              children: [
                LabeledRow(
                    label: s.summaryMoney, value: money(s, draft.moneyDirams)),
                if (draft.pointsDirams > 0)
                  LabeledRow(
                      label: s.summaryPoints,
                      value: money(s, draft.pointsDirams)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (methods.isEmpty)
            EmptyState(title: s.noMethodsEnabled, scene: EmptyScene.wifiOff)
          else
            for (final m in methods)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: LiniyaCard(
                  key: Key('method_${m.apiValue}'),
                  onTap: () => _open(context, m),
                  child: Row(
                    children: [
                      Icon(payMethodIcon(m), color: context.accent),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.payMethodTitle(m),
                                style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: LiniyaType.cardTitle,
                                    color: context.ink)),
                            const SizedBox(height: 2),
                            Text(s.payMethodHint(m),
                                style: TextStyle(
                                    fontSize: LiniyaType.caption,
                                    color: context.inkSubtle)),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: context.inkSubtle),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
