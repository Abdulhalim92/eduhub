import '../../core/error/api_error.dart';
import '../../core/materials/material_content_logic.dart';
import '../models/material_content_models.dart';
import '../models/material_models.dart';
import 'mock_material_content_seed.dart';
import 'mock_material_data.dart';

class _Entry {
  _Entry(this.content, this.versions);
  MaterialContent content;
  List<MaterialVersion> versions; // новые первыми
}

/// Содержимое и история версий материалов в памяти для DataMode.mock.
/// Данные создаются лениво при первом обращении: версия 1 берётся из демо-данных элемента.
class MockMaterialContentStore {
  MockMaterialContentStore(this._items,
      {DateTime Function()? now, this.author = mockMaterialAuthor})
      : _now = now ?? DateTime.now;

  final MockMaterialStore _items;
  final DateTime Function() _now;
  final String author;
  final Map<int, _Entry> _entries = {};

  _Entry _entry(int centerId, int itemId) {
    final (_, item) = _items.find(centerId, itemId);
    return _entries.putIfAbsent(itemId, () {
      final content = defaultMaterialContent(item);
      final first = MaterialVersion(
        number: 1,
        savedAt: item.createdAt ?? _now(),
        author: author,
        snapshot: MaterialSnapshot(
          title: item.title,
          format: item.format ?? MaterialFormat.link,
          url: item.url,
          content: content,
        ),
      );
      return _Entry(content, [first]);
    });
  }

  MaterialDetail detail(int centerId, int itemId) {
    final e = _entry(centerId, itemId);
    final (topic, item) = _items.find(centerId, itemId);
    final v = e.versions.first;
    return MaterialDetail(
      item: item,
      topic: topic.copyWith(items: const []),
      content: e.content,
      versionNumber: v.number,
      updatedAt: v.savedAt,
      updatedBy: v.author,
    );
  }

  List<MaterialVersion> versions(int centerId, int itemId) =>
      List.unmodifiable(_entry(centerId, itemId).versions);

  /// Сохранение: проверка, применение к элементу, новая версия. Если ничего не изменилось,
  /// новая версия не создаётся и возвращается текущая.
  MaterialVersion save(int centerId, int itemId, MaterialEdit edit) {
    final e = _entry(centerId, itemId);
    final (_, item) = _items.find(centerId, itemId);
    if (item.kind != ContentKind.material) {
      throw const ApiException(
          code: 'VALIDATION', message: 'Это не материал');
    }
    final issues = validateMaterialEdit(edit);
    if (issues.isNotEmpty) {
      throw ApiException(
        code: 'VALIDATION',
        message: 'Проверьте поля материала',
        fields: {for (final k in issues.entries) k.key.name: k.value.name},
      );
    }
    final clean = edit.copyWith(title: edit.title.trim(), url: edit.url.trim());
    final before = MaterialEdit.fromItem(item, e.content);
    final changed = changedFields(before, clean);
    if (changed.isEmpty) return e.versions.first;
    _items.applyMaterialEdit(centerId, itemId, clean);
    e.content = clean.content;
    return _push(e, clean, changed, clean.note.trim());
  }

  /// Восстановление создаёт НОВУЮ версию со снимком выбранной; статус, дата и тема не меняются.
  MaterialVersion restore(int centerId, int itemId, int number) {
    final e = _entry(centerId, itemId);
    final (_, item) = _items.find(centerId, itemId);
    final matches = e.versions.where((v) => v.number == number);
    if (matches.isEmpty) {
      throw const ApiException(
          code: 'NOT_FOUND',
          message: 'Версия не найдена (хранятся последние $maxMaterialVersions)');
    }
    final snap = matches.first.snapshot;
    final before = MaterialEdit.fromItem(item, e.content);
    if (snap == before.snapshot) {
      throw const ApiException(
          code: 'VALIDATION', message: 'Это уже текущая версия');
    }
    final target = before.copyWith(
      title: snap.title,
      format: snap.format,
      url: snap.url,
      content: snap.content,
    );
    final changed = changedFields(before, target);
    _items.applyMaterialEdit(centerId, itemId, target);
    e.content = snap.content;
    return _push(e, target, changed, '', restoredFrom: number);
  }

  /// Копия содержимого для дубликата элемента (история копии начинается заново).
  void copyContent(int centerId, int fromItemId, int toItemId) {
    final src = _entry(centerId, fromItemId);
    final (_, copy) = _items.find(centerId, toItemId);
    _entries[toItemId] = _Entry(src.content, [
      MaterialVersion(
        number: 1,
        savedAt: _now(),
        author: author,
        snapshot: MaterialSnapshot(
          title: copy.title,
          format: copy.format ?? MaterialFormat.link,
          url: copy.url,
          content: src.content,
        ),
      ),
    ]);
  }

  MaterialVersion _push(_Entry e, MaterialEdit edit, List<String> changed,
      String note,
      {int? restoredFrom}) {
    final v = MaterialVersion(
      number: nextVersionNumber(e.versions),
      savedAt: _now(),
      author: author,
      snapshot: edit.snapshot,
      note: note.runes.length > 200
          ? String.fromCharCodes(note.runes.take(200))
          : note,
      changed: changed,
      restoredFrom: restoredFrom,
    );
    e.versions = appendVersion(e.versions, v);
    return v;
  }
}
