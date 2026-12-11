import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'salary_agreements_screen.dart';
import 'salary_history_screen.dart';
import 'salary_month_screen.dart';

/// Три входа на вкладке «Зарплата»: этот месяц, история выплат, схема выплат.
class SalaryInsightsLinks extends StatelessWidget {
  const SalaryInsightsLinks({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    Widget tile(IconData icon, String title, String subtitle, Widget screen) =>
        ListTile(
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: context.infoBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: cs.primary),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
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
