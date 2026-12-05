import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/receipt/receipt_doc.dart';
import 'package:liniya_mobile/core/receipt/receipt_pdf.dart';
import 'package:liniya_mobile/data/models/billing_models.dart';
import 'package:liniya_mobile/data/models/role_models.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';

ByteData font(String path) =>
    ByteData.sublistView(Uint8List.fromList(File(path).readAsBytesSync()));

PaymentReceipt receipt({
  String child = 'Алишер Рахимов',
  String group = 'Python Junior A2',
  String center = 'Сино Академия',
  PayMethod method = PayMethod.cash,
  PaymentStatus status = PaymentStatus.reconciled,
}) =>
    PaymentReceipt(
      id: 1,
      receiptNumber: 'R-1-2026-000042',
      centerName: center,
      childName: child,
      title: '$group · 2026-12',
      originalAmountDirams: 52000,
      pointsDiscountDirams: 2000,
      paidAmountDirams: 50000,
      methodLabel: 'Наличные',
      paidAt: DateTime(2026, 12, 4, 14, 30),
      status: status,
      method: method,
      groupName: group,
      period: '2026-12',
      cashierName: 'Нигина Хасанова',
      shiftLabel: 'Смена 4.12, день',
      paymentId: 7,
    );

void main() {
  final regular = font('assets/fonts/Roboto-Regular.ttf');
  final bold = font('assets/fonts/Roboto-Bold.ttf');

  test('SYS-DOC-010: PDF квитанции начинается с %PDF и не пустой', () async {
    final doc = ReceiptDoc.fromReceipt(receipt(), AppStrings(AppLocale.ru));
    final bytes = await buildReceiptPdf(doc, regular: regular, bold: bold);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(5000), reason: 'шрифт встроен, файл не пустой');
    expect(String.fromCharCodes(bytes.skip(bytes.length - 12)), contains('%%EOF'));
  });

  test('кириллица и таджикские буквы не ломают генерацию на трёх языках', () async {
    for (final locale in AppLocale.values) {
      final doc = ReceiptDoc.fromReceipt(
          receipt(child: 'Ғуломов Ҷамшед Ӯрунбоевич', group: 'Ҳисоб ва риёзӣ'),
          AppStrings(locale));
      final bytes = await buildReceiptPdf(doc, regular: regular, bold: bold);
      expect(bytes.length, greaterThan(5000), reason: locale.code);
    }
  });

  test('очень длинные имена и названия не приводят к исключению', () async {
    final long = List.filled(40, 'Длинноеназвание').join(' ');
    final doc = ReceiptDoc.fromReceipt(
        receipt(child: long, group: long, center: long), AppStrings(AppLocale.ru));
    final bytes = await buildReceiptPdf(doc, regular: regular, bold: bold);
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  test('сторнированная квитанция тоже строится и помечена статусом', () async {
    final doc = ReceiptDoc.fromReceipt(
        receipt(status: PaymentStatus.reversed), AppStrings(AppLocale.ru));
    expect(doc.statusLabel, 'Сторнирован');
    expect(isReversedReceipt(doc), isTrue);
    final bytes = await buildReceiptPdf(doc, regular: regular, bold: bold);
    expect(bytes.length, greaterThan(5000));
  });

  test('ReceiptDoc: «не фискальный документ», кассир и смена для наличных, баллы отдельной строкой', () {
    final s = AppStrings(AppLocale.ru);
    final doc = ReceiptDoc.fromReceipt(receipt(), s);
    expect(doc.notice, 'Не фискальный документ');
    final labels = doc.rows.map((r) => r.$1).toList();
    expect(labels, containsAll(['Кассир', 'Смена', 'Оплачено деньгами', 'Оплачено баллами']));
    expect(doc.totalValue, '520 с.');
    expect(doc.title, contains('R-1-2026-000042'));
    expect(doc.plainText, contains('Не фискальный документ'));
    expect(doc.fileName, 'receipt-R-1-2026-000042.pdf');
    // Для карты кассира нет.
    final card = ReceiptDoc.fromReceipt(
        PaymentReceipt(
          id: 2,
          receiptNumber: 'R-1-2026-000043',
          centerName: 'Центр',
          childName: 'Ученик',
          title: '',
          originalAmountDirams: 100,
          pointsDiscountDirams: 0,
          paidAmountDirams: 100,
          methodLabel: '',
          paidAt: DateTime(2026, 12, 4),
          method: PayMethod.card,
        ),
        s);
    expect(card.rows.map((r) => r.$1), isNot(contains('Кассир')));
    expect(card.rows.map((r) => r.$1), isNot(contains('Оплачено баллами')));
  });
}
