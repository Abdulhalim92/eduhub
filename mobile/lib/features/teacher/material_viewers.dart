import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../data/models/material_content_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import 'materials_item_tile.dart';
import 'note_view.dart';

/// Просмотр содержимого материала по формату: конспект, ссылка/видео, файл (pdf, презентация, аудио).
/// Реального просмотрщика файлов нет: для файла показываются имя и сведения из содержимого.
class MaterialViewer extends StatelessWidget {
  const MaterialViewer({super.key, required this.item, required this.content});

  final ContentItem item;
  final MaterialContent content;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    switch (item.format ?? MaterialFormat.link) {
      case MaterialFormat.note:
        if (content.body.trim().isEmpty) {
          return Text(s.noteEmpty,
              key: const Key('note-empty'),
              style: const TextStyle(color: LiniyaColors.slate500));
        }
        return NoteView(key: const Key('note-view'), body: content.body);
      case MaterialFormat.link:
      case MaterialFormat.video:
        return _CopyCard(
          key: const Key('link-card'),
          icon: contentIcon(item),
          title: item.title,
          value: item.url,
          meta: [
            if (item.format == MaterialFormat.video && content.durationSec != null)
              s.durationLabel(content.durationSec!),
          ],
          copyLabel: s.copyLink,
        );
      case MaterialFormat.pdf:
      case MaterialFormat.slides:
      case MaterialFormat.audio:
        final f = item.format!;
        return _CopyCard(
          key: const Key('file-card'),
          icon: contentIcon(item),
          title: item.url,
          value: item.url,
          showValue: false,
          meta: [
            s.formatLabel(f.name),
            if (content.fileSizeBytes != null) s.fileSize(content.fileSizeBytes!),
            if (content.pages != null)
              f == MaterialFormat.slides
                  ? s.slidesCount(content.pages!)
                  : s.pagesCount(content.pages!),
            if (content.durationSec != null) s.durationLabel(content.durationSec!),
          ],
          copyLabel: s.copyFileName,
          hint: s.fileViewerHint,
        );
    }
  }
}

/// Карточка с названием, сведениями и кнопкой копирования (url_launcher в проекте нет,
/// поэтому «открыть во внешнем приложении» заменено копированием).
class _CopyCard extends StatelessWidget {
  const _CopyCard({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.meta,
    required this.copyLabel,
    this.showValue = true,
    this.hint,
  });

  final IconData icon;
  final String title;
  final String value;
  final List<String> meta;
  final String copyLabel;
  final bool showValue;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 32, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15)),
                      if (meta.isNotEmpty)
                        Text(meta.join(' · '),
                            style: const TextStyle(
                                fontSize: 12, color: LiniyaColors.slate500)),
                    ],
                  ),
                ),
              ],
            ),
            if (showValue) ...[
              const SizedBox(height: 10),
              SelectableText(value,
                  style: const TextStyle(color: LiniyaColors.brand)),
            ],
            if (hint != null) ...[
              const SizedBox(height: 8),
              Text(hint!,
                  style: const TextStyle(
                      fontSize: 12, color: LiniyaColors.slate500)),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('material-copy'),
                icon: const Icon(Icons.copy, size: 18),
                label: Text(copyLabel),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: value));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(s.linkCopied)));
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
