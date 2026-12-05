import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../../app/design/design.dart';
import '../../core/receipt/receipt_doc.dart';
import '../../core/receipt/receipt_pdf.dart';
import '../../data/models/role_models.dart';
import 'receipt_paper.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';

/// Сохраняет или отправляет готовый PDF. По умолчанию — пакет `printing`:
/// в вебе скачивает файл, на Android и iOS открывает системное меню «Поделиться / Сохранить».
typedef ReceiptPdfSink = Future<void> Function(Uint8List bytes, String fileName);

Future<void> defaultPdfSink(Uint8List bytes, String fileName) =>
    Printing.sharePdf(bytes: bytes, filename: fileName);

/// Просмотр квитанции в приложении без скачивания, кнопки «Скачать PDF» и «Поделиться».
/// PDF собирается только по нажатию, экранный лист строится из тех же данных.
class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen({
    super.key,
    required this.receipt,
    this.pdfSink = defaultPdfSink,
    this.pdfBuilder = buildReceiptPdfFromAssets,
  });

  final PaymentReceipt receipt;
  final ReceiptPdfSink pdfSink;
  final Future<Uint8List> Function(ReceiptDoc doc) pdfBuilder;

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  bool _busy = false;

  Future<void> _download(ReceiptDoc doc) => _run(() async {
        final bytes = await widget.pdfBuilder(doc);
        await widget.pdfSink(bytes, doc.fileName);
      });

  Future<void> _copy(ReceiptDoc doc) async {
    final messenger = ScaffoldMessenger.of(context);
    final text = L10n.of(context).receiptCopied;
    messenger.showSnackBar(SnackBar(content: Text(text)));
    try {
      await Clipboard.setData(ClipboardData(text: doc.plainText));
    } catch (_) {
      // Буфер обмена недоступен: пользователь видит текст квитанции на экране.
    }
  }

  Future<void> _share(ReceiptDoc doc) => _run(() async {
        if (kIsWeb) {
          // В вебе системного меню «Поделиться» нет: копируем текст квитанции.
          await _copy(doc);
          return;
        }
        final bytes = await widget.pdfBuilder(doc);
        await widget.pdfSink(bytes, doc.fileName);
      });

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await job();
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.pdfFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final doc = ReceiptDoc.fromReceipt(widget.receipt, s);
    return Scaffold(
      appBar: AppBar(title: Text(s.receiptTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ReceiptPaper(doc: doc),
          const SizedBox(height: 16),
          LiniyaButton(
            key: const Key('receiptDownload'),
            label: s.downloadPdf,
            icon: Icons.download_outlined,
            expanded: true,
            loading: _busy,
            onPressed: () => _download(doc),
          ),
          const SizedBox(height: 8),
          LiniyaButton.secondary(
            key: const Key('receiptShare'),
            label: s.share,
            icon: Icons.ios_share_outlined,
            expanded: true,
            onPressed: _busy ? null : () => _share(doc),
          ),
          const SizedBox(height: 8),
          LiniyaButton.text(
            key: const Key('receiptCopy'),
            label: s.copyReceipt,
            icon: Icons.copy_outlined,
            expanded: true,
            onPressed: () => _copy(doc),
          ),
        ],
      ),
    );
  }
}
