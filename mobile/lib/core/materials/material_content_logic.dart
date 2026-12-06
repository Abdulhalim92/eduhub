import '../../data/models/material_content_models.dart';
import '../../data/models/material_models.dart';

/// Максимум версий, которые хранятся на материал. Старые вытесняются, номера не переиспользуются.
const int maxMaterialVersions = 10;

const int materialTitleMin = 3;
const int materialTitleMax = 120;
const int materialDescriptionMax = 1000;
const int materialBodyMax = 20000;
const int materialFileNameMax = 255;

// --- разбор конспекта ---

/// Фрагмент строки конспекта: обычный или **жирный**.
class NoteSpan {
  const NoteSpan(this.text, {this.bold = false});
  final String text;
  final bool bold;

  @override
  bool operator ==(Object other) =>
      other is NoteSpan && other.text == text && other.bold == bold;

  @override
  int get hashCode => Object.hash(text, bold);
}

enum NoteBlockKind { heading, bullet, paragraph }

/// Блок конспекта. [level] 1..3 только у заголовка.
class NoteBlock {
  const NoteBlock(this.kind, this.spans, {this.level = 0});
  final NoteBlockKind kind;
  final List<NoteSpan> spans;
  final int level;

  String get plain => spans.map((s) => s.text).join();
}

/// Простой разбор разметки конспекта. Поддержано: `# `, `## `, `### ` — заголовки,
/// `- `, `* `, `• ` — пункты списка, `**текст**` — жирный; остальное — абзацы.
/// Пустые строки пропускаются; непарные `**` остаются обычным текстом.
List<NoteBlock> parseNote(String body) {
  final blocks = <NoteBlock>[];
  for (final raw in body.replaceAll('\r\n', '\n').split('\n')) {
    final line = raw.trimRight();
    if (line.trim().isEmpty ||
        RegExp(r'^(#{1,3}|[-*•])$').hasMatch(line.trim())) {
      continue;
    }
    final h = RegExp(r'^(#{1,3})\s+(.*)$').firstMatch(line.trimLeft());
    if (h != null) {
      final text = h.group(2)!.trim();
      if (text.isEmpty) continue;
      blocks.add(NoteBlock(NoteBlockKind.heading, parseInline(text),
          level: h.group(1)!.length));
      continue;
    }
    final b = RegExp(r'^[-*•]\s+(.*)$').firstMatch(line.trimLeft());
    if (b != null) {
      final text = b.group(1)!.trim();
      if (text.isEmpty) continue;
      blocks.add(NoteBlock(NoteBlockKind.bullet, parseInline(text)));
      continue;
    }
    blocks.add(NoteBlock(NoteBlockKind.paragraph, parseInline(line.trim())));
  }
  return blocks;
}

/// Делит строку по парным `**`. Если маркеров нечётное число, последний — обычный текст.
List<NoteSpan> parseInline(String text) {
  final parts = text.split('**');
  if (parts.length == 1) return [NoteSpan(text)];
  final pairs = (parts.length - 1) ~/ 2;
  final spans = <NoteSpan>[];
  var i = 0;
  for (var p = 0; p < pairs; p++) {
    if (parts[i].isNotEmpty) spans.add(NoteSpan(parts[i]));
    if (parts[i + 1].isNotEmpty) spans.add(NoteSpan(parts[i + 1], bold: true));
    i += 2;
  }
  final tail = parts.sublist(i).join('**');
  if (tail.isNotEmpty) spans.add(NoteSpan(tail));
  return spans;
}

// --- кнопки панели редактора: чистые преобразования текста ---

/// Результат правки текста: новый текст и выделение.
class TextEditResult {
  const TextEditResult(this.text, this.start, this.end);
  final String text;
  final int start;
  final int end;
}

(int, int) _lineBounds(String text, int start, int end) {
  final a = start.clamp(0, text.length);
  final b = end.clamp(0, text.length);
  final from = text.lastIndexOf('\n', a == 0 ? 0 : a - 1);
  final ls = (a == 0 || from < 0) ? 0 : from + 1;
  var le = text.indexOf('\n', b);
  if (le < 0) le = text.length;
  return (ls, le);
}

/// Заголовок текущей строки по кругу: обычная → `# ` → `## ` → обычная.
TextEditResult toggleHeading(String text, int start, int end) {
  final (ls, le) = _lineBounds(text, start, start);
  final line = text.substring(ls, le);
  String next;
  if (line.startsWith('## ')) {
    next = line.substring(3);
  } else if (line.startsWith('# ')) {
    next = '#$line';
  } else {
    next = '# ${line.replaceFirst(RegExp(r'^[-*•]\s+'), '')}';
  }
  final out = text.replaceRange(ls, le, next);
  final delta = next.length - line.length;
  final pos = (start + delta).clamp(ls, ls + next.length);
  return TextEditResult(out, pos, pos);
}

/// Пункты списка: если все строки выделения уже со `- `, префикс снимается, иначе ставится.
TextEditResult toggleBullet(String text, int start, int end) {
  final (ls, le) = _lineBounds(text, start, end);
  final lines = text.substring(ls, le).split('\n');
  final allBullets = lines.every((l) => l.startsWith('- '));
  final next = [
    for (final l in lines)
      allBullets ? l.substring(2) : (l.startsWith('- ') ? l : '- ${l.replaceFirst(RegExp(r'^#{1,3}\s+'), '')}'),
  ].join('\n');
  final out = text.replaceRange(ls, le, next);
  return TextEditResult(out, ls, ls + next.length);
}

/// Жирный: оборачивает выделение в `**`, повторное нажатие снимает; без выделения
/// вставляет пару маркеров и ставит курсор между ними.
TextEditResult toggleBold(String text, int start, int end) {
  final a = start.clamp(0, text.length);
  final b = end.clamp(a, text.length);
  final hasBefore = a >= 2 && text.substring(a - 2, a) == '**';
  final hasAfter = b + 2 <= text.length && text.substring(b, b + 2) == '**';
  if (a != b && hasBefore && hasAfter) {
    final out = text.replaceRange(b, b + 2, '').replaceRange(a - 2, a, '');
    return TextEditResult(out, a - 2, b - 2);
  }
  if (a == b) {
    final out = text.replaceRange(a, a, '****');
    return TextEditResult(out, a + 2, a + 2);
  }
  final out = text.replaceRange(b, b, '**').replaceRange(a, a, '**');
  return TextEditResult(out, a + 2, b + 2);
}

// --- проверка ---

enum MaterialField { title, url, body, description }

enum MaterialIssue {
  titleLength,
  urlRequired,
  urlInvalid,
  fileRequired,
  fileNameInvalid,
  bodyRequired,
  bodyTooLong,
  descriptionTooLong,
}

/// Единые правила для экрана и mock-репозитория. Пустая карта — данные допустимы.
/// Ссылка (link, video) — http/https; файл (pdf, slides, audio) — имя без разделителей пути;
/// конспект — непустой текст.
Map<MaterialField, MaterialIssue> validateMaterialEdit(MaterialEdit e) {
  final out = <MaterialField, MaterialIssue>{};
  final title = e.title.trim();
  if (title.runes.length < materialTitleMin ||
      title.runes.length > materialTitleMax) {
    out[MaterialField.title] = MaterialIssue.titleLength;
  }
  final url = e.url.trim();
  switch (e.format) {
    case MaterialFormat.link:
    case MaterialFormat.video:
      if (url.isEmpty) {
        out[MaterialField.url] = MaterialIssue.urlRequired;
      } else if (!isValidWebUrl(url)) {
        out[MaterialField.url] = MaterialIssue.urlInvalid;
      }
    case MaterialFormat.pdf:
    case MaterialFormat.slides:
    case MaterialFormat.audio:
      if (url.isEmpty) {
        out[MaterialField.url] = MaterialIssue.fileRequired;
      } else if (url.runes.length > materialFileNameMax ||
          url.contains('/') ||
          url.contains(r'\')) {
        out[MaterialField.url] = MaterialIssue.fileNameInvalid;
      }
    case MaterialFormat.note:
      if (e.content.body.trim().isEmpty) {
        out[MaterialField.body] = MaterialIssue.bodyRequired;
      } else if (e.content.body.runes.length > materialBodyMax) {
        out[MaterialField.body] = MaterialIssue.bodyTooLong;
      }
  }
  if (e.content.description.runes.length > materialDescriptionMax) {
    out[MaterialField.description] = MaterialIssue.descriptionTooLong;
  }
  return out;
}

bool isValidWebUrl(String raw) {
  final u = Uri.tryParse(raw.trim());
  return u != null &&
      (u.scheme == 'http' || u.scheme == 'https') &&
      u.host.isNotEmpty;
}

// --- версии ---

/// Какие поля отличаются. Ключи стабильны, подписи берёт слой интерфейса.
List<String> changedFields(MaterialEdit before, MaterialEdit after) {
  final c = <String>[];
  if (before.title.trim() != after.title.trim()) c.add('title');
  if (before.format != after.format) c.add('format');
  if (before.url.trim() != after.url.trim()) c.add('url');
  if (before.content.description != after.content.description) {
    c.add('description');
  }
  if (before.content.body != after.content.body) c.add('body');
  if (before.content.attachments != after.content.attachments) {
    c.add('attachments');
  }
  if (before.content.fileSizeBytes != after.content.fileSizeBytes ||
      before.content.pages != after.content.pages ||
      before.content.durationSec != after.content.durationSec) {
    c.add('fileMeta');
  }
  if (before.status != after.status) c.add('status');
  if (before.openAt != after.openAt) c.add('openAt');
  if (before.topicId != after.topicId) c.add('topic');
  return c;
}

/// Следующий номер: на единицу больше самой новой версии (даже если старые вытеснены).
int nextVersionNumber(List<MaterialVersion> newestFirst) =>
    newestFirst.isEmpty ? 1 : newestFirst.first.number + 1;

/// Добавляет версию в начало (новые первыми) и оставляет не более [limit] последних.
List<MaterialVersion> appendVersion(
  List<MaterialVersion> newestFirst,
  MaterialVersion v, {
  int limit = maxMaterialVersions,
}) {
  final out = [v, ...newestFirst];
  return out.length > limit ? out.sublist(0, limit) : out;
}
