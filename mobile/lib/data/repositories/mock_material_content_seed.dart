import '../models/material_content_models.dart';
import '../models/material_models.dart';

/// Автор версий в демо-режиме (текущий преподаватель).
const String mockMaterialAuthor = 'Фируза Рахмонова';

const List<String> _noteTemplates = [
  '# {t}\n\n'
      '## Главное\n'
      '- Повторите определения и приведите свой пример к каждому.\n'
      '- Разберите **типичные ошибки** до начала практики.\n'
      '- Сверьтесь с таблицей на последней странице.\n\n'
      '## Порядок работы\n'
      'Сначала прочитайте конспект, затем решите задачи из раздела «Практика». '
      'Вопросы запишите — разберём в начале следующего занятия.',
  '# {t}\n\n'
      'Короткая памятка к занятию. Важно: **не заучивайте**, а понимайте шаги.\n\n'
      '## Шаги\n'
      '- Прочитайте условие и выпишите известные величины.\n'
      '- Выберите правило, которое подходит.\n'
      '- Проверьте результат подстановкой.\n\n'
      '### Дополнительно\n'
      '- Для самопроверки решите три задачи с ответами.',
  '# {t}\n\n'
      '## Словарь\n'
      '- **Термин** — короткое определение своими словами.\n'
      '- **Пример** — ситуация, где термин применяется.\n\n'
      '## Домашнее чтение\n'
      'Прочитайте раздел учебника и отметьте три вопроса, которые остались непонятными.',
];

/// Детерминированное содержимое материала по умолчанию (для демо без сохранённых правок).
/// Размер, страницы и длительность зависят только от id, поэтому повторные запуски совпадают.
MaterialContent defaultMaterialContent(ContentItem item) {
  final id = item.id;
  final format = item.format ?? MaterialFormat.link;
  const desc = 'Материал к теме. Откройте перед занятием и отметьте вопросы.';
  final extra = id % 3 == 0
      ? [MaterialAttachment(name: 'prilozhenie-$id.pdf', sizeBytes: (120 + id % 700) * 1024)]
      : const <MaterialAttachment>[];
  switch (format) {
    case MaterialFormat.note:
      return MaterialContent(
        description: desc,
        body: _noteTemplates[id % _noteTemplates.length]
            .replaceAll('{t}', item.title),
        attachments: extra,
      );
    case MaterialFormat.pdf:
      return MaterialContent(
        description: desc,
        fileSizeBytes: (400 + (id * 37) % 4000) * 1024,
        pages: 4 + id % 28,
        attachments: extra,
      );
    case MaterialFormat.slides:
      return MaterialContent(
        description: desc,
        fileSizeBytes: (1200 + (id * 53) % 9000) * 1024,
        pages: 8 + id % 20,
        attachments: extra,
      );
    case MaterialFormat.audio:
      return MaterialContent(
        description: desc,
        fileSizeBytes: (2500 + (id * 71) % 9000) * 1024,
        durationSec: 300 + (id * 13) % 1500,
        attachments: extra,
      );
    case MaterialFormat.video:
      return MaterialContent(
        description: desc,
        durationSec: 240 + (id * 17) % 1200,
        attachments: extra,
      );
    case MaterialFormat.link:
      return MaterialContent(description: desc, attachments: extra);
  }
}
