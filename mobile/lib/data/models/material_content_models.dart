import 'material_models.dart';

/// Вложение материала: только имя и размер, содержимое файла приложение не хранит.
class MaterialAttachment {
  const MaterialAttachment({required this.name, this.sizeBytes});

  final String name;
  final int? sizeBytes;

  @override
  bool operator ==(Object other) =>
      other is MaterialAttachment &&
      other.name == name &&
      other.sizeBytes == sizeBytes;

  @override
  int get hashCode => Object.hash(name, sizeBytes);
}

/// Содержимое материала: то, что видит ученик внутри. Размеры целые (байты, секунды).
class MaterialContent {
  const MaterialContent({
    this.description = '',
    this.body = '',
    this.attachments = const [],
    this.fileSizeBytes,
    this.pages,
    this.durationSec,
  });

  final String description;

  /// Текст конспекта в простой разметке (`# `, `## `, `- `, `**жирный**`).
  final String body;
  final List<MaterialAttachment> attachments;
  final int? fileSizeBytes;
  final int? pages;
  final int? durationSec;

  MaterialContent copyWith({
    String? description,
    String? body,
    List<MaterialAttachment>? attachments,
    int? fileSizeBytes,
    bool clearFileSize = false,
    int? pages,
    int? durationSec,
  }) =>
      MaterialContent(
        description: description ?? this.description,
        body: body ?? this.body,
        attachments: attachments ?? this.attachments,
        fileSizeBytes: clearFileSize ? null : (fileSizeBytes ?? this.fileSizeBytes),
        pages: pages ?? this.pages,
        durationSec: durationSec ?? this.durationSec,
      );

  @override
  bool operator ==(Object other) =>
      other is MaterialContent &&
      other.description == description &&
      other.body == body &&
      other.fileSizeBytes == fileSizeBytes &&
      other.pages == pages &&
      other.durationSec == durationSec &&
      _listEq(other.attachments, attachments);

  @override
  int get hashCode => Object.hash(description, body, fileSizeBytes, pages,
      durationSec, Object.hashAll(attachments));
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Содержательная часть версии. Статус, дата открытия и тема в версию не входят:
/// они управляют видимостью, а не текстом, и «восстановить версию» их не откатывает.
class MaterialSnapshot {
  const MaterialSnapshot({
    required this.title,
    required this.format,
    required this.url,
    required this.content,
  });

  final String title;
  final MaterialFormat format;

  /// Ссылка или имя файла.
  final String url;
  final MaterialContent content;

  @override
  bool operator ==(Object other) =>
      other is MaterialSnapshot &&
      other.title == title &&
      other.format == format &&
      other.url == url &&
      other.content == content;

  @override
  int get hashCode => Object.hash(title, format, url, content);
}

/// Запись истории. [changed] — ключи изменённых полей (см. `changedFields`),
/// [note] — необязательная пометка автора, [restoredFrom] — номер восстановленной версии.
class MaterialVersion {
  const MaterialVersion({
    required this.number,
    required this.savedAt,
    required this.author,
    required this.snapshot,
    this.note = '',
    this.changed = const [],
    this.restoredFrom,
  });

  final int number;
  final DateTime savedAt;
  final String author;
  final MaterialSnapshot snapshot;
  final String note;
  final List<String> changed;
  final int? restoredFrom;
}

/// Всё, что преподаватель правит в редакторе материала (кроме вложенного статуса версии).
/// Значения сравниваются по содержимому: так редактор понимает, есть ли несохранённые правки.
class MaterialEdit {
  const MaterialEdit({
    required this.title,
    required this.format,
    required this.url,
    required this.content,
    required this.status,
    required this.topicId,
    this.openAt,
    this.note = '',
  });

  final String title;
  final MaterialFormat format;
  final String url;
  final MaterialContent content;
  final PublishStatus status;
  final DateTime? openAt;
  final int topicId;

  /// Короткая пометка к версии. В сравнение «есть правки» не входит.
  final String note;

  MaterialSnapshot get snapshot => MaterialSnapshot(
      title: title, format: format, url: url, content: content);

  MaterialEdit copyWith({
    String? title,
    MaterialFormat? format,
    String? url,
    MaterialContent? content,
    PublishStatus? status,
    DateTime? openAt,
    bool clearOpenAt = false,
    int? topicId,
    String? note,
  }) =>
      MaterialEdit(
        title: title ?? this.title,
        format: format ?? this.format,
        url: url ?? this.url,
        content: content ?? this.content,
        status: status ?? this.status,
        openAt: clearOpenAt ? null : (openAt ?? this.openAt),
        topicId: topicId ?? this.topicId,
        note: note ?? this.note,
      );

  factory MaterialEdit.fromItem(ContentItem item, MaterialContent content) =>
      MaterialEdit(
        title: item.title,
        format: item.format ?? MaterialFormat.link,
        url: item.url,
        content: content,
        status: item.status,
        openAt: item.openAt,
        topicId: item.topicId,
      );

  @override
  bool operator ==(Object other) =>
      other is MaterialEdit &&
      other.title == title &&
      other.format == format &&
      other.url == url &&
      other.content == content &&
      other.status == status &&
      other.openAt == openAt &&
      other.topicId == topicId &&
      other.note == note;

  @override
  int get hashCode =>
      Object.hash(title, format, url, content, status, openAt, topicId, note);
}

/// Экран материала: элемент, его тема (без вложенных элементов), содержимое и сведения о версии.
class MaterialDetail {
  const MaterialDetail({
    required this.item,
    required this.topic,
    required this.content,
    required this.versionNumber,
    required this.updatedAt,
    required this.updatedBy,
  });

  final ContentItem item;
  final Topic topic;
  final MaterialContent content;
  final int versionNumber;
  final DateTime updatedAt;
  final String updatedBy;
}
