import '../../data/models/billing_models.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../money/dirams.dart';

/// Содержимое квитанции в виде готовых строк. Из одного [ReceiptDoc] строятся и экранный
/// «лист», и PDF, поэтому они всегда совпадают. Квитанция не фискальный документ (Q-026).
class ReceiptDoc {
  const ReceiptDoc({
    required this.title,
    required this.number,
    required this.centerName,
    required this.statusLabel,
    required this.status,
    required this.rows,
    required this.totalLabel,
    required this.totalValue,
    required this.notice,
    required this.referenceLabel,
    required this.reference,
    required this.fileName,
  });

  final String title;
  final String number;
  final String centerName;
  final String statusLabel;
  final PaymentStatus status;

  /// Пары «подпись — значение» в порядке вывода.
  final List<(String, String)> rows;
  final String totalLabel;
  final String totalValue;
  final String notice;
  final String referenceLabel;
  final String reference;
  final String fileName;

  factory ReceiptDoc.fromReceipt(PaymentReceipt r, AppStrings s) {
    String m(int d) => Dirams.format(d, currencyLabel: s.somoniShort);
    final method = r.method == null ? r.methodLabel : s.payMethodTitle(r.method!);
    final rows = <(String, String)>[
      (s.receiptCenter, r.centerName),
      (s.receiptStudent, r.childName),
      (s.receiptGroup, r.groupName.isEmpty ? s.notSpecified : r.groupName),
      if (r.period.isNotEmpty) (s.receiptMonth, s.month(r.period)),
      (s.receiptMethod, method),
      (s.receiptStatus, s.paymentStatus(r.status)),
      (s.receiptDate, s.formatDateTime(r.paidAt)),
      if (r.cashierName.isNotEmpty) (s.cashierLabel, r.cashierName),
      if (r.shiftLabel.isNotEmpty) (s.shiftLabel, r.shiftLabel),
      (s.receiptMoney, m(r.paidAmountDirams)),
      if (r.pointsDiscountDirams > 0) (s.receiptPoints, m(r.pointsDiscountDirams)),
    ];
    return ReceiptDoc(
      title: '${s.receiptTitle} № ${r.receiptNumber}',
      number: r.receiptNumber,
      centerName: r.centerName,
      statusLabel: s.paymentStatus(r.status),
      status: r.status,
      rows: rows,
      totalLabel: s.receiptTotal,
      totalValue: m(r.originalAmountDirams),
      notice: s.receiptNotFiscal,
      referenceLabel: s.receiptReference,
      reference: r.referenceCode,
      fileName: s.receiptFileName(r.receiptNumber),
    );
  }

  /// Текст для «Поделиться» без PDF (буфер обмена в вебе).
  String get plainText {
    final b = StringBuffer()
      ..writeln(title)
      ..writeln(centerName);
    for (final (l, v) in rows) {
      b.writeln('$l: $v');
    }
    b
      ..writeln('$totalLabel: $totalValue')
      ..writeln(notice)
      ..write('$referenceLabel: $reference');
    return b.toString();
  }
}
