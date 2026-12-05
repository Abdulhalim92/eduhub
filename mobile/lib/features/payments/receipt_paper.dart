import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/receipt/receipt_doc.dart';
import '../../data/models/billing_models.dart';

/// Экранный «лист» квитанции: те же строки, что и в PDF ([ReceiptDoc]). Читается прямо
/// в приложении, скачивать файл не нужно.
class ReceiptPaper extends StatelessWidget {
  const ReceiptPaper({super.key, required this.doc});

  final ReceiptDoc doc;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final paper = dark ? LiniyaColors.darkSurface : LiniyaColors.surface;
    final status = switch (doc.status) {
      PaymentStatus.reconciled => LiniyaStatus.success,
      PaymentStatus.reversed => LiniyaStatus.archived,
      PaymentStatus.rejected => LiniyaStatus.danger,
      _ => LiniyaStatus.info,
    };
    return Container(
      key: const Key('receiptPaper'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: paper,
        borderRadius: BorderRadius.circular(LiniyaRadii.card),
        border: Border.all(color: dark ? LiniyaColors.darkBorder : LiniyaColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc.title,
                        key: const Key('receiptTitle'),
                        style: TextStyle(
                            fontSize: LiniyaType.sectionTitle,
                            fontWeight: FontWeight.w800,
                            color: context.ink)),
                    const SizedBox(height: 2),
                    Text(doc.centerName,
                        style: TextStyle(
                            fontSize: LiniyaType.body, color: context.inkSubtle)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(status: status, label: doc.statusLabel),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: context.hairline),
          const SizedBox(height: 6),
          for (final (label, value) in doc.rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(label,
                        style: TextStyle(
                            fontSize: LiniyaType.caption + 1,
                            color: context.inkSubtle)),
                  ),
                  Expanded(
                    flex: 6,
                    child: Text(value,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: LiniyaType.body,
                            fontWeight: FontWeight.w600,
                            color: context.ink)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Divider(height: 1, color: context.hairline),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(doc.totalLabel,
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: context.ink)),
              ),
              Text(doc.totalValue,
                  key: const Key('receiptTotal'),
                  style: TextStyle(
                      fontSize: LiniyaType.sectionTitle,
                      fontWeight: FontWeight.w800,
                      color: context.ink,
                      fontFeatures: LiniyaType.tabular)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc.notice,
                        key: const Key('receiptNotice'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: LiniyaColors.amber700)),
                    const SizedBox(height: 2),
                    Text('${doc.referenceLabel}: ${doc.reference}',
                        style: TextStyle(
                            fontSize: LiniyaType.caption, color: context.inkSubtle)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 64,
                height: 64,
                padding: const EdgeInsets.all(4),
                color: Colors.white,
                child: CustomPaint(painter: _ReferenceMatrixPainter(doc.reference)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Условная матрица по коду проверки (внешний вид QR; настоящий QR в PDF).
class _ReferenceMatrixPainter extends CustomPainter {
  _ReferenceMatrixPainter(this.seed);

  final String seed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = LiniyaColors.heading;
    const grid = 11;
    final cell = size.width / grid;
    var h = 17;
    for (final c in seed.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    for (var r = 0; r < grid; r++) {
      for (var c = 0; c < grid; c++) {
        final corner = (r < 3 && c < 3) ||
            (r < 3 && c >= grid - 3) ||
            (r >= grid - 3 && c < 3);
        h = (h * 1103515245 + 12345) & 0x7fffffff;
        if (corner || (h >> 16) % 2 == 0) {
          canvas.drawRect(
              Rect.fromLTWH(c * cell, r * cell, cell - 0.5, cell - 0.5), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ReferenceMatrixPainter old) => old.seed != seed;
}
