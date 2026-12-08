import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/materials/material_pdf.dart';
import 'package:liniya_mobile/core/receipt/receipt_pdf.dart'
    show kReceiptFontRegular, kReceiptFontBold;

ByteData _font(String path) =>
    ByteData.sublistView(Uint8List.fromList(File(path).readAsBytesSync()));

void main() {
  late ByteData regular;
  late ByteData bold;

  setUpAll(() {
    regular = _font(kReceiptFontRegular);
    bold = _font(kReceiptFontBold);
  });

  test('PDF материала начинается с %PDF и не пустой', () async {
    final bytes = await buildMaterialPdf(
      title: 'Дроби',
      subtitle: 'Математика · 6 класс',
      sections: const [
        MaterialPdfSection(label: 'Страница 1', text: 'Что такое дробь.'),
        MaterialPdfSection(label: 'Страница 2', text: 'Сложение дробей.'),
      ],
      regular: regular,
      bold: bold,
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(500));
  });

  test('пустые разделы не роняют сборку (плейсхолдер)', () async {
    final bytes = await buildMaterialPdf(
      title: 'Без содержимого',
      sections: const [
        MaterialPdfSection(text: '   '),
        MaterialPdfSection(text: ''),
      ],
      regular: regular,
      bold: bold,
    );
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
