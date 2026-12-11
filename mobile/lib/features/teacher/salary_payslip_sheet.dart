import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../core/money/dirams.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';

/// Расчётный лист одного начисления: занятие, дата, схема и формула (расшифровка суммы).
String _schemeLabel(String type) {
  switch (type) {
    case 'fixed':
      return 'Фиксированная ставка';
    case 'perhead':
      return 'Подушевая оплата';
    case 'revshare':
      return 'Процент от выручки';
    default:
      return type;
  }
}

void showPayslipSheet(
  BuildContext context,
  SalaryAccrual accrual,
  AppStrings s,
) {
  final dt = s.formatDateTime(accrual.at);
  final totalFormatted =
      Dirams.format(accrual.amountDirams, currencyLabel: s.somoniShort);
  final messenger = ScaffoldMessenger.of(context);

  showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: ctx.successBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.receipt_long_outlined,
                    color: ctx.successFg,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Расчётный лист',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                      Text(
                        'Подтверждённое начисление',
                        style: TextStyle(
                          fontSize: 12,
                          color: ctx.successFg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _payslipRow(ctx, 'Занятие', '#${accrual.lessonId}'),
            const Divider(height: 16),
            _payslipRow(ctx, 'Дата начисления', dt),
            const Divider(height: 16),
            _payslipRow(ctx, 'Схема расчёта', _schemeLabel(accrual.schemeType)),
            const Divider(height: 16),
            _payslipRow(
              ctx,
              'Формула / детали',
              accrual.detail.isNotEmpty
                  ? accrual.detail
                  : 'Стандартный расчёт',
            ),
            const Divider(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Итого к выплате',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                Text(
                  totalFormatted,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: ctx.successFg,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () {
                final text = 'Расчётный лист «Линия»\n'
                    'Занятие: #${accrual.lessonId}\n'
                    'Дата: $dt\n'
                    'Схема: ${_schemeLabel(accrual.schemeType)}\n'
                    'Детали: ${accrual.detail.isNotEmpty ? accrual.detail : 'Стандартный расчёт'}\n'
                    'Итого: $totalFormatted';
                Clipboard.setData(ClipboardData(text: text)).then<void>(
                  (_) {},
                  onError: (_, __) {},
                );
                Navigator.pop(ctx);
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Расчётный лист скопирован в буфер обмена'),
                  ),
                );
              },
              icon: const Icon(Icons.copy_outlined, size: 18),
              label: const Text('Скопировать расчётный лист'),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.close),
            ),
          ],
        ),
      );
    },
  );
}

Widget _payslipRow(BuildContext context, String label, String value) {
  final cs = Theme.of(context).colorScheme;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 130,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: context.inkSubtle,
          ),
        ),
      ),
      Expanded(
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: cs.onSurface,
          ),
        ),
      ),
    ],
  );
}

