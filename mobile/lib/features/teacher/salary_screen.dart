import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/money/dirams.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Вкладка «Зарплата»: схемы расчёта и ведомость начислений преподавателя (CTR-PAY-010, CTR-PAY-030).
class SalaryScreen extends StatelessWidget {
  const SalaryScreen({super.key, required this.appState});

  final AppState appState;

  String _schemeTitle(SalaryScheme sc, String somoni) {
    switch (sc.type) {
      case 'fixed':
        return 'Фикс за урок · ${Dirams.format(sc.rateDirams, currencyLabel: somoni)}';
      case 'perhead':
        return 'Подушевая · ${Dirams.format(sc.rateDirams, currencyLabel: somoni)} / ученик';
      case 'revshare':
        return 'Процент (${sc.percent}%) от ${Dirams.format(sc.lessonPriceDirams, currencyLabel: somoni)}';
      default:
        return sc.type;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final schemes = appState.schemes;
    final accruals = appState.accruals;
    final totalDirams = accruals.fold<int>(0, (sum, a) => sum + a.amountDirams);

    return RefreshIndicator(
      onRefresh: appState.refreshTeacherWorkspace,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: LiniyaColors.sidebar,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.totalEarned,
                    style: const TextStyle(
                      fontSize: 13,
                      color: LiniyaColors.slate200,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    Dirams.format(totalDirams, currencyLabel: s.somoniShort),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Проведённых занятий в ведомости: ${accruals.length}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: LiniyaColors.slate200,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            s.salarySchemes,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: LiniyaColors.heading,
            ),
          ),
          const SizedBox(height: 8),
          if (schemes.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Индивидуальные схемы расчёта ещё не настроены',
                  style: TextStyle(color: LiniyaColors.slate500),
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: schemes.asMap().entries.map((entry) {
                  final sc = entry.value;
                  return Column(
                    children: [
                      if (entry.key > 0) const Divider(height: 1),
                      ListTile(
                        leading: const Icon(
                          Icons.calculate_outlined,
                          color: LiniyaColors.brand,
                        ),
                        title: Text(
                          sc.groupName ??
                              (sc.groupId != null
                                  ? 'Группа #${sc.groupId}'
                                  : 'По умолчанию'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(_schemeTitle(sc, s.somoniShort)),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          const SizedBox(height: 18),
          Text(
            s.salaryAccruals,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: LiniyaColors.heading,
            ),
          ),
          const SizedBox(height: 8),
          if (accruals.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Начислений пока нет — проведите занятие в журнале.',
                  style: TextStyle(color: LiniyaColors.slate500),
                ),
              ),
            )
          else
            ...accruals.map(
              (a) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: LiniyaColors.emerald50,
                      child: Icon(
                        Icons.check_circle_outline,
                        color: LiniyaColors.emerald700,
                      ),
                    ),
                    title: Text(
                      a.detail.isNotEmpty ? a.detail : 'Занятие #${a.lessonId}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${a.at.year}-${a.at.month.toString().padLeft(2, '0')}-${a.at.day.toString().padLeft(2, '0')} · ${a.schemeType}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: LiniyaColors.slate500,
                      ),
                    ),
                    trailing: Text(
                      '+${Dirams.format(a.amountDirams, currencyLabel: s.somoniShort)}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: LiniyaColors.emerald700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
