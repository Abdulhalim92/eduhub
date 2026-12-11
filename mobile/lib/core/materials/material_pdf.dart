import 'dart:typed_data';

import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../receipt/receipt_pdf.dart' show kReceiptFontRegular, kReceiptFontBold;

/// Раздел материала для сборки PDF: необязательный заголовок + текст.
class MaterialPdfSection {
  const MaterialPdfSection({this.label, required this.text});
  final String? label;
  final String text;
}

/// Собирает mock-PDF материала из его текстового содержимого (чистый Dart, работает
/// в вебе и на устройствах). Реальных файлов в моках нет — документ формируется из
/// текста конспекта/страниц. Шрифты передаются байтами (встроенный TTF нужен для
/// кириллицы и таджикских букв; см. assets/fonts/LICENSES.md).
Future<Uint8List> buildMaterialPdf({
  required String title,
  String subtitle = '',
  required List<MaterialPdfSection> sections,
  required ByteData regular,
  required ByteData bold,
}) async {
  final base = pw.Font.ttf(regular);
  final strong = pw.Font.ttf(bold);
  final pdf = pw.Document(
    title: title,
    theme: pw.ThemeData.withFont(base: base, bold: strong),
  );

  const ink = PdfColor.fromInt(0xFF111827);
  const subtle = PdfColor.fromInt(0xFF6B7280);
  const line = PdfColor.fromInt(0xFFE1E4E8);

  final visibleSections =
      sections.where((s) => s.text.trim().isNotEmpty).toList();

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      header: (ctx) => ctx.pageNumber == 1
          ? pw.SizedBox()
          : pw.Container(
              alignment: pw.Alignment.centerRight,
              margin: const pw.EdgeInsets.only(bottom: 8),
              child: pw.Text(title,
                  style: const pw.TextStyle(fontSize: 9, color: subtle)),
            ),
      footer: (ctx) => pw.Container(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: subtle)),
      ),
      build: (ctx) => [
        pw.Text(title,
            style: pw.TextStyle(font: strong, fontSize: 18, color: ink)),
        if (subtitle.trim().isNotEmpty) ...[
          pw.SizedBox(height: 4),
          pw.Text(subtitle,
              style: const pw.TextStyle(fontSize: 11, color: subtle)),
        ],
        pw.SizedBox(height: 10),
        pw.Divider(color: line, thickness: 0.8),
        pw.SizedBox(height: 6),
        if (visibleSections.isEmpty)
          pw.Text('Содержимое пока не заполнено.',
              style: const pw.TextStyle(fontSize: 12, color: subtle))
        else
          for (final section in visibleSections) ...[
            if (section.label != null && section.label!.trim().isNotEmpty) ...[
              pw.SizedBox(height: 8),
              pw.Text(section.label!,
                  style: pw.TextStyle(font: strong, fontSize: 12, color: ink)),
              pw.SizedBox(height: 4),
            ],
            pw.Text(section.text.trim(),
                style: const pw.TextStyle(fontSize: 12, lineSpacing: 3, color: ink)),
            pw.SizedBox(height: 6),
          ],
      ],
    ),
  );

  return pdf.save();
}

/// Загружает встроенные шрифты и собирает PDF материала.
Future<Uint8List> buildMaterialPdfFromAssets({
  required String title,
  String subtitle = '',
  required List<MaterialPdfSection> sections,
}) async {
  final regular = await rootBundle.load(kReceiptFontRegular);
  final bold = await rootBundle.load(kReceiptFontBold);
  return buildMaterialPdf(
    title: title,
    subtitle: subtitle,
    sections: sections,
    regular: regular,
    bold: bold,
  );
}
