import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../core/error/api_error.dart';
import '../../core/salary/accrual_query.dart';
import '../../core/salary/payout_status.dart';
import '../../core/salary/salary_calc.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../../state/teaching_overview.dart';
import 'salary_accruals_screen.dart';
import 'salary_payout_section.dart' show channelLabel;

/// «История выплат»: 6 последних месяцев — начислено, статус и факт выплаты, расшифровка по урокам.
/// Итоги по месяцам (диаграмма), выбор месяца и разбор Итоги по месяцам (диаграмма), выбор месяца и разбор
/// центр → курс → филиал. Данные: 1 запрос начислений на центр за весь диапазон, агрегация на клиенте.
/// Преподаватель видит только свои начисления (BR-022).
class SalaryHistoryScreen extends StatefulWidget {
  const SalaryHistoryScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<SalaryHistoryScreen> createState() => _SalaryHistoryScreenState();
}

class _SalaryHistoryScreenState extends State<SalaryHistoryScreen> {
  SalaryHistoryResult? _data;
  Object? _error;
  bool _loading = true;
  String? _selected; // MonthTotal.key
  List<SalaryPayout> _payouts = const [];
  bool _payoutsNA = false; // в режиме API выплат на сервере нет

  /// Фильтр центра; null — все центры преподавателя.
  int? _centerId;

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
      final r = await widget.appState.teaching.salaryHistory(force: force);
      final payouts = <SalaryPayout>[];
      var failed = 0;
      var na = 0;
      final centers = widget.appState.teaching.teacherMemberships();
      await Future.wait([
        for (final m in centers)
          () async {
            try {
              payouts.addAll(await widget.appState
                  .listTeacherPayouts(centerId: m.tenantId));
            } catch (e) {
              // Выплаты — дополнение: без них история начислений остаётся рабочей.
              failed++;
              if (e is ApiException && e.isNotAvailable) na++;
            }
          }(),
      ]);
      if (!mounted) return;
      setState(() {
        _payouts = payouts;
        _payoutsNA = centers.isNotEmpty && na == failed && failed == centers.length;
        _data = r;
        _selected ??= r.months.isEmpty ? null : r.months.first.key;
      });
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
    return Scaffold(
      appBar: AppBar(title: Text(s.salaryHistoryTitle)),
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
                      style: TextStyle(color: context.dangerFg)),
                  TextButton(onPressed: _load, child: Text(s.retry)),
                ],
              )
            else if (data != null)
              ..._content(s, data),
          ],
        ),
      ),
    );
  }

  /// Месяц в разрезе выбранного центра: итоги и разбивка только по нему.
  MonthTotal _forCenter(MonthTotal m) {
    final id = _centerId;
    if (id == null) return m;
    final cs = m.centers.where((c) => c.centerId == id).toList();
    return MonthTotal(
      m.year,
      m.month,
      cs.fold<int>(0, (a, c) => a + c.totalDirams),
      cs.fold<int>(0, (a, c) => a + c.lessons),
      cs,
    );
  }

  List<Widget> _content(AppStrings s, SalaryHistoryResult data) {
    final centers = widget.appState.teaching.teacherMemberships();
    final months = [for (final m in data.months) _forCenter(m)];
    final chartMonths = months.reversed.toList();
    final selected = months.where((m) => m.key == _selected);
    final month = selected.isEmpty ? null : selected.first;
    return [
      if (data.failedCenters.isNotEmpty)
        Card(
          color: context.dangerBg,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              s.historyCentersFailed(data.failedCenters.length),
              style: TextStyle(color: context.dangerFg),
            ),
          ),
        ),
      if (centers.length > 1) ...[
        DropdownButtonFormField<int?>(
          key: const Key('historyCenterFilter'),
          initialValue: _centerId,
          isExpanded: true,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.apartment_outlined),
            isDense: true,
          ),
          items: [
            DropdownMenuItem<int?>(value: null, child: Text(s.allMyCenters)),
            for (final c in centers)
              DropdownMenuItem<int?>(
                value: c.tenantId,
                child: Text(c.tenantName, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() => _centerId = v),
        ),
        const SizedBox(height: 10),
      ],
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: SalaryBarChart(
            values: [for (final m in chartMonths) m.totalDirams],
            labels: [for (final m in chartMonths) s.monthShort(m.month)],
          ),
        ),
      ),
      const SizedBox(height: 10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final m in months) ...[
              ChoiceChip(
                label: Text('${s.monthShort(m.month)} ${m.year % 100}'),
                selected: _selected == m.key,
                onSelected: (_) => setState(() => _selected = m.key),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (month != null) ..._monthDetails(s, month),
    ];
  }

  Widget _payoutCard(AppStrings s, MonthTotal month) {
    String money(int d) => Dirams.format(d, currencyLabel: s.somoniShort);
    String date(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
    if (_payoutsNA) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(s.tr3(
              'Выплаты недоступны в режиме API.',
              'Пардохтҳо дар ҳолати API дастрас нестанд.',
              'Payouts are not available in API mode.')),
        ),
      );
    }
    final mp = monthPayout(
      year: month.year,
      month: month.month,
      accrued: month.totalDirams,
      payouts: [
        for (final p in _payouts)
          if (_centerId == null || p.centerId == _centerId) p,
      ],
    );
    final (String label, Color bg, Color fg) = switch (mp.state) {
      PayoutState.paid => (
          s.tr3('Выплачено', 'Пардохт шуд', 'Paid'),
          context.successBg,
          context.successFg
        ),
      PayoutState.partial => (
          s.tr3('Выплачено частично', 'Қисман пардохт шуд', 'Partially paid'),
          context.warningBg,
          context.warningFg
        ),
      PayoutState.awaiting => (
          s.tr3('Ожидает выплаты', 'Дар интизори пардохт', 'Awaiting payout'),
          context.warningBg,
          context.warningFg
        ),
      PayoutState.none => (
          s.tr3('Нет начислений', 'Ҳисобкунӣ нест', 'Nothing accrued'),
          context.altSurface,
          context.inkSubtle
        ),
    };
    return Card(
      key: Key('payoutCard-${month.key}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(s.tr3('Выплата за месяц', 'Пардохт барои моҳ',
                      'Monthly payout'),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                Container(
                  key: Key('payoutState-${mp.state.name}'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                      color: bg, borderRadius: BorderRadius.circular(8)),
                  child: Text(label,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: fg)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _kv(s.tr3('Начислено', 'Ҳисоб шуд', 'Accrued'), money(mp.accrued)),
            _kv(s.tr3('Выплачено', 'Пардохт шуд', 'Paid'), money(mp.paid)),
            if (mp.state == PayoutState.partial ||
                mp.state == PayoutState.awaiting)
              _kv(s.tr3('Осталось', 'Боқӣ', 'Remaining'), money(mp.remaining)),
            for (final p in mp.payouts)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(Icons.payments_outlined,
                        size: 16, color: context.inkSubtle),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${date(p.paidAt)} · ${channelLabel(s, p.channel)}'
                        '${p.requisites.isNotEmpty ? ' · ${p.requisites}' : ''}',
                        style:
                            TextStyle(fontSize: 12, color: context.inkSubtle),
                      ),
                    ),
                    Text(money(p.amountDirams),
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: Key('lessonsBreakdown-${month.key}'),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: Text(s.tr3('Расшифровка по урокам',
                    'Тафсил аз рӯи дарсҳо', 'Breakdown by lessons')),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SalaryAccrualsScreen(
                      appState: widget.appState,
                      initialFilters: AccrualFilters(
                        centerId: _centerId,
                        from: DateTime(month.year, month.month, 1),
                        to: DateTime(month.year, month.month + 1, 0),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: TextStyle(fontSize: 13, color: context.inkSubtle)),
            Text(v,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          ],
        ),
      );

  List<Widget> _monthDetails(AppStrings s, MonthTotal month) {
    String money(int d) => Dirams.format(d, currencyLabel: s.somoniShort);
    return [
      Card(
        child: ListTile(
          title: Text('${s.monthLong(month.month)} ${month.year}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(s.lessonsCount(month.lessons)),
          trailing: Text(money(month.totalDirams),
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        ),
      ),
      _payoutCard(s, month),
      if (month.centers.isEmpty)
        EmptyStateIllustration(
          title: s.historyEmptyMonth,
          subtitle: s.historyEmptyMonthHint,
        )
      else ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(s.historyBreakdownHint,
              style: TextStyle(color: context.inkSubtle)),
        ),
        for (final c in month.centers)
          Card(
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(c.centerName,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(s.lessonsCount(c.lessons)),
              trailing: Text(money(c.totalDirams),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final co in c.courses) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                            co.course.isEmpty ? s.courseNotSpecified : co.course,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      Text(money(co.totalDirams)),
                    ],
                  ),
                  for (final b in co.branches)
                    Padding(
                      padding: const EdgeInsets.only(left: 14, top: 2),
                      child: Row(
                        children: [
                          Icon(Icons.place_outlined,
                              size: 14, color: context.inkSubtle),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${b.branch.isEmpty ? s.branchNotSpecified : b.branch} · ${s.lessonsCount(b.lessons)}',
                              style: TextStyle(
                                  fontSize: 12, color: context.inkSubtle),
                            ),
                          ),
                          Text(money(b.totalDirams),
                              style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
      ],
    ];
  }
}
