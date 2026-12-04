import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../core/salary/salary_calc.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// «Этот месяц»: начислено по проведённым занятиям и оценка по запланированным.
/// Проведённые и плановые занятия разделены; оценка явно помечена «не гарантия».
class SalaryMonthScreen extends StatefulWidget {
  const SalaryMonthScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<SalaryMonthScreen> createState() => _SalaryMonthScreenState();
}

class _SalaryMonthScreenState extends State<SalaryMonthScreen> {
  MonthForecast? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await widget.appState.teaching.monthForecast(force: force);
      if (mounted) setState(() => _data = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final data = _data;
    String money(int d) => Dirams.format(d, currencyLabel: s.somoniShort);
    return Scaffold(
      appBar: AppBar(title: Text(s.salaryMonthTitle)),
      body: RefreshIndicator(
        onRefresh: () => _load(force: true),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_loading && data == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null && data == null)
              Column(
                children: [
                  Text(formatUserError(_error!, s),
                      style: const TextStyle(color: LiniyaColors.red700)),
                  TextButton(onPressed: _load, child: Text(s.retry)),
                ],
              )
            else if (data != null) ...[
              _block(
                title: s.monthAccrued,
                subtitle: s.monthConductedLessons(data.conductedLessons),
                value: money(data.accruedDirams),
                color: LiniyaColors.emerald700,
                icon: Icons.check_circle_outline,
              ),
              _block(
                title: s.monthPlannedEstimate,
                subtitle: s.monthPlannedLessons(data.plannedLessons),
                value: '≈ ${money(data.plannedDirams)}',
                color: LiniyaColors.amber700,
                icon: Icons.schedule,
              ),
              _block(
                title: s.monthTotalEstimate,
                subtitle: s.estimateDisclaimer,
                value: '≈ ${money(data.estimatedTotalDirams)}',
                color: LiniyaColors.brand,
                icon: Icons.insights_outlined,
              ),
              if (data.unpricedLessons > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(s.monthUnpriced(data.unpricedLessons),
                      style: const TextStyle(color: LiniyaColors.amber700)),
                ),
              Text(s.monthPerCenter,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              for (final c in data.centers)
                Card(
                  child: ListTile(
                    title: Text(c.centerName,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${s.monthAccrued}: ${money(c.accruedDirams)} · ${s.monthConductedLessons(c.conductedLessons)}\n'
                      '${s.monthPlannedEstimate}: ≈ ${money(c.plannedDirams)} · ${s.monthPlannedLessons(c.plannedLessons)}',
                    ),
                    isThreeLine: true,
                    trailing: Text('≈ ${money(c.estimatedTotalDirams)}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              const SizedBox(height: 8),
              Text(s.estimateAssumption,
                  style: const TextStyle(
                      fontSize: 12, color: LiniyaColors.slate500)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _block({
    required String title,
    required String subtitle,
    required String value,
    required Color color,
    required IconData icon,
  }) =>
      Card(
        child: ListTile(
          leading: Icon(icon, color: color),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(subtitle),
          trailing: Text(value,
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w800, color: color)),
        ),
      );
}
