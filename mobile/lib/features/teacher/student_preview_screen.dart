import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/materials/content_logic.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import 'materials_item_tile.dart';

/// «Как увидит ученик»: только чтение. Показывает лишь опубликованные элементы с наступившей
/// датой открытия; при последовательном открытии следующий закрыт, пока предыдущий не сдан.
/// Нажатие на элемент имитирует сдачу, чтобы можно было проверить цепочку.
class StudentPreviewScreen extends StatefulWidget {
  const StudentPreviewScreen({super.key, required this.topic, DateTime? now})
      : _now = now;

  final Topic topic;
  final DateTime? _now;

  @override
  State<StudentPreviewScreen> createState() => _StudentPreviewScreenState();
}

class _StudentPreviewScreenState extends State<StudentPreviewScreen> {
  final Set<int> _submitted = {};

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final now = widget._now ?? DateTime.now();
    final view = studentView(widget.topic, now, submittedIds: _submitted);
    final hidden = widget.topic.items.length - view.length;
    return Scaffold(
      appBar: AppBar(title: Text(s.previewTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(widget.topic.title,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(widget.topic.groupName,
              style: const TextStyle(color: LiniyaColors.slate500)),
          const SizedBox(height: 8),
          Text(s.previewReadOnly,
              style:
                  const TextStyle(fontSize: 12, color: LiniyaColors.amber700)),
          const SizedBox(height: 12),
          if (view.isEmpty)
            EmptyStateIllustration(
                title: s.previewEmpty, subtitle: s.contentEmptyHint)
          else
            for (final v in view)
              Card(
                child: ListTile(
                  key: ValueKey('preview-${v.item.id}'),
                  enabled: !v.locked,
                  leading: Icon(v.locked ? Icons.lock_outline : contentIcon(v.item)),
                  title: Text(v.item.title),
                  subtitle: Text(v.locked
                      ? s.lockedItem
                      : [
                          if (v.item.dueAt != null)
                            s.dueOn(s.formatDate(v.item.dueAt!)),
                          if (v.item.kind == ContentKind.assignment)
                            '${s.maxPointsLabel}: ${v.item.maxPoints}',
                        ].join(' · ')),
                  trailing: _submitted.contains(v.item.id)
                      ? const Icon(Icons.check_circle,
                          color: LiniyaColors.success700)
                      : null,
                  onTap: v.locked
                      ? null
                      : () => setState(() {
                            if (!_submitted.add(v.item.id)) {
                              _submitted.remove(v.item.id);
                            }
                          }),
                ),
              ),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(s.hiddenFromStudents(hidden),
                  style: const TextStyle(
                      fontSize: 12, color: LiniyaColors.slate500)),
            ),
        ],
      ),
    );
  }
}
