import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../l10n/app_strings.dart';

/// Полноэкранный просмотр PDF внутри приложения (пакет `printing`).
/// Документ собирается на лету; реального файла на диске нет.
class PdfViewScreen extends StatelessWidget {
  const PdfViewScreen({
    super.key,
    required this.title,
    required this.builder,
  });

  final String title;
  final Future<Uint8List> Function() builder;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title, overflow: TextOverflow.ellipsis)),
      body: PdfPreview(
        build: (_) => builder(),
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        loadingWidget: const Center(child: CircularProgressIndicator()),
        onError: (context, error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              s.tr3(
                'Не удалось открыть PDF',
                'PDF кушода нашуд',
                'Could not open PDF',
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

/// Открывает [PdfViewScreen] поверх текущего экрана.
Future<void> openPdfView(
  BuildContext context, {
  required String title,
  required Future<Uint8List> Function() builder,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PdfViewScreen(title: title, builder: builder),
    ),
  );
}
