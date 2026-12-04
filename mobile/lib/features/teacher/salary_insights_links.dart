import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'salary_accruals_screen.dart';
import 'salary_agreements_screen.dart';
import 'salary_history_screen.dart';
import 'salary_month_screen.dart';

/// Три входа на вкладке «Зарплата»: этот месяц, история, мои договорённости.
class SalaryInsightsLinks extends StatelessWidget {
  const SalaryInsightsLinks({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    Widget tile(IconData icon, String title, String subtitle, Widget screen) =>
        ListTile(
          leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => screen)),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Column(
          children: [
            tile(Icons.insights_outlined, s.salaryMonthTitle,
                s.salaryMonthSubtitle, SalaryMonthScreen(appState: appState)),
            const Divider(height: 1),
            tile(Icons.history, s.salaryHistoryTitle, s.salaryHistorySubtitle,
                SalaryHistoryScreen(appState: appState)),
            const Divider(height: 1),
            tile(Icons.receipt_long_outlined, s.accrualsTitle,
                s.accrualsSubtitle, SalaryAccrualsScreen(appState: appState)),
            const Divider(height: 1),
            tile(
                Icons.handshake_outlined,
                s.salaryAgreementsTitle,
                s.salaryAgreementsSubtitle,
                SalaryAgreementsScreen(appState: appState)),
          ],
        ),
      ),
    );
  }
}
