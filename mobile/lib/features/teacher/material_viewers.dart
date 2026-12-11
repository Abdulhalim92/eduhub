import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../core/materials/material_pdf.dart';
import '../../data/models/material_content_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../shared/pdf_view_screen.dart';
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
              style: TextStyle(color: context.inkSubtle));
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
        return _FileContentView(item: item, content: content);
      case MaterialFormat.audio:
        return _CopyCard(
          key: const Key('file-card'),
          icon: contentIcon(item),
          title: item.url,
          value: item.url,
          showValue: false,
          meta: [
            s.formatLabel(MaterialFormat.audio.name),
            if (content.fileSizeBytes != null) s.fileSize(content.fileSizeBytes!),
            if (content.durationSec != null) s.durationLabel(content.durationSec!),
          ],
          copyLabel: s.copyFileName,
          hint: s.fileViewerHint,
        );
    }
  }
}

/// Просмотр содержимого файла-материала (pdf/слайды): текст содержимого плюс
/// открытие как PDF. Реального файла нет — PDF формируется из текста.
class _FileContentView extends StatelessWidget {
  const _FileContentView({required this.item, required this.content});

  final ContentItem item;
  final MaterialContent content;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final f = item.format ?? MaterialFormat.pdf;
    final body = content.body.trim();
    final meta = <String>[
      s.formatLabel(f.name),
      if (content.fileSizeBytes != null) s.fileSize(content.fileSizeBytes!),
      if (content.pages != null)
        f == MaterialFormat.slides
            ? s.slidesCount(content.pages!)
            : s.pagesCount(content.pages!),
      if (content.durationSec != null) s.durationLabel(content.durationSec!),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(contentIcon(item),
                size: 28, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                  if (meta.isNotEmpty)
                    Text(meta.join(' · '),
                        style: TextStyle(
                            fontSize: 12, color: context.inkSubtle)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (body.isEmpty)
          Text(s.noteEmpty,
              key: const Key('file-empty'),
              style: TextStyle(color: context.inkSubtle))
        else
          NoteView(key: const Key('file-note-view'), body: body),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('open-content-pdf'),
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
          label: Text(s.tr3('Открыть как PDF', 'Кушодани PDF', 'Open as PDF')),
          onPressed: () => openPdfView(
            context,
            title: item.title,
            builder: () => buildMaterialPdfFromAssets(
              title: item.title,
              subtitle: content.description.isNotEmpty
                  ? content.description
                  : item.url,
              sections: [MaterialPdfSection(text: body)],
            ),
          ),
        ),
      ],
    );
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
                            style: TextStyle(
                                fontSize: 12, color: context.inkSubtle)),
                    ],
                  ),
                ),
              ],
            ),
            if (showValue) ...[
              const SizedBox(height: 10),
              SelectableText(value,
                  style: TextStyle(color: context.accent)),
            ],
            if (hint != null) ...[
              const SizedBox(height: 8),
              Text(hint!,
                  style: TextStyle(
                      fontSize: 12, color: context.inkSubtle)),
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
