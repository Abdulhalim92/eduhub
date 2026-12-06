import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import 'amount_step_screen.dart';
import 'payment_widgets.dart';

/// Шаг 1 оплаты: выбор месяца и группы среди неоплаченных начислений.
class ChargePickerScreen extends StatelessWidget {
  const ChargePickerScreen({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.chooseCharge)),
      body: ListenableBuilder(
        listenable: appState.payments,
        builder: (context, _) {
          final open = [
            for (final c in appState.payments.charges)
              if (c.isOpen) c,
          ]..sort((a, b) => a.period.compareTo(b.period));
          if (open.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: EmptyState(title: s.nothingToPay, scene: EmptyScene.checklist),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(s.chooseChargeHint),
              const SizedBox(height: 12),
              for (final c in open)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ChargeCard(
                    charge: c,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) =>
                          AmountStepScreen(appState: appState, charge: c),
                    )),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
