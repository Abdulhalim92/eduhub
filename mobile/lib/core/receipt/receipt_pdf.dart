import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../data/models/billing_models.dart';
import 'receipt_doc.dart';

/// Пути встроенных шрифтов (Apache-2.0, см. assets/fonts/LICENSES.md). Без встроенного TTF
/// кириллица и таджикские буквы в PDF не отображаются.
const String kReceiptFontRegular = 'assets/fonts/Roboto-Regular.ttf';
const String kReceiptFontBold = 'assets/fonts/Roboto-Bold.ttf';

/// Собирает PDF квитанции (чистый Dart, работает в вебе и на устройствах).
/// Шрифты передаются байтами, чтобы функция не зависела от `rootBundle` и проверялась тестом.
Future<Uint8List> buildReceiptPdf(
  ReceiptDoc doc, {
  required ByteData regular,
  required ByteData bold,
}) async {
  final base = pw.Font.ttf(regular);
  final strong = pw.Font.ttf(bold);
  final pdf = pw.Document(
    title: doc.title,
    author: doc.centerName,
    theme: pw.ThemeData.withFont(base: base, bold: strong),
  );

  const ink = PdfColor.fromInt(0xFF111827);
  const subtle = PdfColor.fromInt(0xFF6B7280);
  const line = PdfColor.fromInt(0xFFE1E4E8);
  const warn = PdfColor.fromInt(0xFFB45309);

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(doc.title,
                        style: pw.TextStyle(
                            font: strong, fontSize: 15, color: ink)),
                    pw.SizedBox(height: 3),
                    pw.Text(doc.centerName,
                        style: const pw.TextStyle(fontSize: 11, color: subtle)),
                  ],
                ),
              ),
              pw.SizedBox(width: 10),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: line),
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Text(doc.statusLabel,
                    style: pw.TextStyle(font: strong, fontSize: 10, color: ink)),
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Divider(color: line, thickness: 0.8),
          for (final (label, value) in doc.rows)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    flex: 4,
                    child: pw.Text(label,
                        style: const pw.TextStyle(fontSize: 10, color: subtle)),
                  ),
                  pw.Expanded(
                    flex: 6,
                    child: pw.Text(value,
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(font: strong, fontSize: 10.5, color: ink)),
                  ),
                ],
              ),
            ),
          pw.Divider(color: line, thickness: 0.8),
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(doc.totalLabel,
                    style: pw.TextStyle(font: strong, fontSize: 12, color: ink)),
              ),
              pw.Text(doc.totalValue,
                  style: pw.TextStyle(font: strong, fontSize: 14, color: ink)),
            ],
          ),
          pw.Spacer(),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(doc.notice,
                        style: pw.TextStyle(font: strong, fontSize: 10, color: warn)),
                    pw.SizedBox(height: 3),
                    pw.Text('${doc.referenceLabel}: ${doc.reference}',
                        style: const pw.TextStyle(fontSize: 9, color: subtle)),
                  ],
                ),
              ),
              pw.SizedBox(
                width: 64,
                height: 64,
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: doc.reference,
                  drawText: false,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return pdf.save();
}

/// Загружает шрифты из ассетов и собирает PDF.
Future<Uint8List> buildReceiptPdfFromAssets(ReceiptDoc doc) async {
  final regular = await rootBundle.load(kReceiptFontRegular);
  final bold = await rootBundle.load(kReceiptFontBold);
  return buildReceiptPdf(doc, regular: regular, bold: bold);
}

/// Сторнированная квитанция остаётся читаемой, но помечена статусом.
bool isReversedReceipt(ReceiptDoc doc) => doc.status == PaymentStatus.reversed;
