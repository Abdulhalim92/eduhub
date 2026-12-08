import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

const List<String> _ruMonths = [
  'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь', 'Июль',
  'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
];

String _periodLabel(DateTime d) => '${_ruMonths[d.month - 1]} ${d.year}';

String channelLabel(AppStrings s, PayoutChannel c) {
  switch (c) {
    case PayoutChannel.card:
      return s.tr3('Карта', 'Корт', 'Card');
    case PayoutChannel.cashCenter:
      return s.tr3('Наличные в центре', 'Нақд дар марказ', 'Cash at center');
    case PayoutChannel.bankTransfer:
      return s.tr3('Банковский перевод', 'Интиқоли бонкӣ', 'Bank transfer');
  }
}

/// Раздел «Выплаты» на экране зарплаты: способ получения (задаёт преподаватель),
/// статус текущего месяца и история выплат. Способ хранится локально; история —
/// из репозитория (в моках — сид + демо-выплата).
class SalaryPayoutSection extends StatefulWidget {
  const SalaryPayoutSection({super.key, required this.appState});

  final AppState appState;

  @override
  State<SalaryPayoutSection> createState() => _SalaryPayoutSectionState();
}

class _SalaryPayoutSectionState extends State<SalaryPayoutSection> {
  List<SalaryPayout> _payouts = const [];
  bool _loading = true;
  bool _notAvailable = false;
  bool _busy = false;

  AppState get _app => widget.appState;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await _app.listTeacherPayouts();
      if (mounted) setState(() => _payouts = list);
    } catch (e) {
      if (mounted && e is ApiException && e.isNotAvailable) {
        setState(() => _notAvailable = true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _currentMonthAccrued {
    final now = DateTime.now();
    return _app.accruals
        .where((a) => a.at.year == now.year && a.at.month == now.month)
        .fold<int>(0, (sum, a) => sum + a.amountDirams);
  }

  String get _currentPeriod => _periodLabel(DateTime.now());

  SalaryPayout? get _currentPayout {
    for (final p in _payouts) {
      if (p.periodLabel == _currentPeriod) return p;
    }
    return null;
  }

  Future<void> _openMethodSheet() async {
    final method = await showModalBottomSheet<TeacherPayoutMethod>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _PayoutMethodSheet(initial: _app.payoutMethod),
    );
    if (method != null) await _app.setPayoutMethod(method);
  }

  Future<void> _emulatePayout() async {
    final s = L10n.of(context);
    final amount = _currentMonthAccrued;
    if (amount <= 0) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _app.emulateTeacherPayout(
        periodLabel: _currentPeriod,
        amountDirams: amount,
      );
      await _load();
      messenger.showSnackBar(SnackBar(
        content: Text(s.tr3('Выплата проведена (демо)', 'Пардохт анҷом ёфт (намоишӣ)',
            'Payout completed (demo)')),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final method = _app.payoutMethod;
    final isMock = _app.mode == DataMode.mock;

    return AnimatedBuilder(
      animation: _app,
      builder: (context, _) {
        final current = _currentPayout;
        final accrued = _currentMonthAccrued;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Text(
              s.tr3('Выплаты', 'Пардохтҳо', 'Payouts'),
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface),
            ),
            const SizedBox(height: 8),
            // Способ получения.
            Card(
              child: ListTile(
                leading: Icon(Icons.account_balance_wallet_outlined,
                    color: cs.primary),
                title: Text(
                  s.tr3('Куда начисляют', 'Ба куҷо пардохт', 'Where you get paid'),
                  style: const TextStyle(fontSize: 12.5),
                ),
                subtitle: Text(
                  method.needsRequisites && method.requisites.isNotEmpty
                      ? '${channelLabel(s, method.channel)} · ${method.requisites}'
                      : channelLabel(s, method.channel),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700),
                ),
                trailing: TextButton(
                  onPressed: _openMethodSheet,
                  child: Text(s.tr3('Изменить', 'Тағйир', 'Change')),
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Статус текущего месяца.
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_currentPeriod,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.tr3('Начислено', 'Ҳисоб шуд', 'Accrued'),
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                        Text(
                          Dirams.format(accrued, currencyLabel: s.somoniShort),
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (current != null)
                      _statusPill(
                        s.tr3('Выплачено ${_dateShort(current.paidAt)}',
                            'Пардохт шуд ${_dateShort(current.paidAt)}',
                            'Paid ${_dateShort(current.paidAt)}'),
                        context.successBg,
                        context.successFg,
                      )
                    else ...[
                      _statusPill(
                        s.tr3('Ожидает выплаты', 'Дар интизори пардохт',
                            'Awaiting payout'),
                        context.warningBg,
                        context.warningFg,
                      ),
                      if (isMock && accrued > 0) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          key: const Key('emulatePayout'),
                          onPressed: _busy ? null : _emulatePayout,
                          icon: const Icon(Icons.science_outlined, size: 18),
                          label: Text(s.tr3('Имитировать выплату центром',
                              'Имитацияи пардохт', 'Simulate center payout')),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              s.tr3('История выплат', 'Таърихи пардохтҳо', 'Payout history'),
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface),
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_notAvailable)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    s.tr3('История выплат недоступна в режиме API.',
                        'Таърих дар ҳолати API дастрас нест.',
                        'Payout history is not available in API mode.'),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              )
            else if (_payouts.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(s.tr3('Выплат пока не было.', 'Пардохтҳо ҳанӯз набуд.',
                      'No payouts yet.')),
                ),
              )
            else
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < _payouts.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: context.successBg,
                          child: Icon(Icons.payments_outlined,
                              color: context.successFg, size: 18),
                        ),
                        title: Text(_payouts[i].periodLabel,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${channelLabel(s, _payouts[i].channel)} · ${_dateShort(_payouts[i].paidAt)}'
                          '${_payouts[i].requisites.isNotEmpty ? ' · ${_payouts[i].requisites}' : ''}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Text(
                          Dirams.format(_payouts[i].amountDirams,
                              currencyLabel: s.somoniShort),
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: context.successFg),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  String _dateShort(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  Widget _statusPill(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
        child: Text(text,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
      );
}

class _PayoutMethodSheet extends StatefulWidget {
  const _PayoutMethodSheet({required this.initial});

  final TeacherPayoutMethod initial;

  @override
  State<_PayoutMethodSheet> createState() => _PayoutMethodSheetState();
}

class _PayoutMethodSheetState extends State<_PayoutMethodSheet> {
  late PayoutChannel _channel;
  late final TextEditingController _req;

  @override
  void initState() {
    super.initState();
    _channel = widget.initial.channel;
    _req = TextEditingController(text: widget.initial.requisites);
  }

  @override
  void dispose() {
    _req.dispose();
    super.dispose();
  }

  bool get _needsReq => _channel != PayoutChannel.cashCenter;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: context.hairline,
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            s.tr3('Способ получения зарплаты', 'Тарзи гирифтани маош',
                'Salary payout method'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          for (final c in PayoutChannel.values)
            RadioListTile<PayoutChannel>(
              value: c,
              groupValue: _channel,
              contentPadding: EdgeInsets.zero,
              title: Text(channelLabel(s, c)),
              onChanged: (v) => setState(() => _channel = v!),
            ),
          if (_needsReq) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _req,
              decoration: InputDecoration(
                labelText: _channel == PayoutChannel.card
                    ? s.tr3('Номер карты', 'Рақами корт', 'Card number')
                    : s.tr3('Счёт / реквизиты', 'Ҳисоб / реквизитҳо',
                        'Account / details'),
                prefixIcon: const Icon(Icons.credit_card),
              ),
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton(
            key: const Key('savePayoutMethod'),
            onPressed: () {
              Navigator.pop(
                context,
                TeacherPayoutMethod(
                  channel: _channel,
                  requisites: _needsReq ? _req.text.trim() : '',
                ),
              );
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
  }
}
