import '../../core/error/api_error.dart';
import '../models/teacher_chat_models.dart';
import '../models/journal_models.dart';

/// Именованные родители демо-данных: ученик → (имя родителя, кем приходится,
/// идентификатор чата). Остальным ученикам родитель называется по ученику.
/// Телефонов нет: преподаватель их не видит.
const Map<int, (String, String, int)> _namedParents = {
  118: ('Парвина Ашурова', 'мама Нигины', 1),
  119: ('Фаррух Каримов', 'папа Азиза', 2),
  106: ('Мунира Рахимова', 'мама Мадины', 5),
};

const int _centerChatId = 4;
const int _seedGroupChatId = 3;
const int _seedGroupId = 10;

/// Хранилище чатов преподавателя для mock-режима: история в памяти.
///
/// Отправленное сообщение появляется сразу; повтор с тем же ключом
/// идемпотентности возвращает прежнее сообщение. Непрочитанные сбрасываются
/// отметкой прочтения. Время сидов считается от момента создания, поэтому
/// подписи («18:41», «Вчера») не зависят от даты запуска.
class MockTeacherChatStore {
  MockTeacherChatStore({
    DateTime? now,
    required Iterable<TeacherGroup> Function() groups,
  })  : _groups = groups,
        _now = now ?? DateTime.now() {
    _seed();
  }

  final Iterable<TeacherGroup> Function() _groups;
  final DateTime _now;
  final Map<int, List<TeacherChatMessage>> _messages = {};
  final Map<int, int> _unread = {};
  final Map<String, TeacherChatMessage> _byKey = {};
  int _nextId = 1;

  DateTime _ago({int days = 0, int hours = 0, int minutes = 0}) =>
      _now.subtract(Duration(days: days, hours: hours, minutes: minutes));

  void _add(int chatId, String text, DateTime at, {required bool fromMe}) {
    (_messages[chatId] ??= []).add(TeacherChatMessage(
      id: _nextId++,
      chatId: chatId,
      text: text,
      sentAt: at,
      fromMe: fromMe,
    ));
  }

  void _seed() {
    _add(
        1,
        'Нигина сегодня отсутствовала на уроке «Web Frontend Start». Всё ли в порядке?',
        _ago(minutes: 45),
        fromMe: true);
    _add(1, 'Добрый вечер! Она приболела, справку принесём в четверг.',
        _ago(minutes: 21),
        fromMe: false);
    _add(1, 'Спасибо, что сообщили о пропуске', _ago(minutes: 20),
        fromMe: false);
    _unread[1] = 2;

    _add(2, 'Азиз сдал домашнее задание по теме «Flexbox».', _ago(hours: 5),
        fromMe: true);
    _add(2, 'Когда будет следующий тест?', _ago(hours: 3), fromMe: false);
    _unread[2] = 1;

    _add(3, 'Материалы к уроку загружены', _ago(days: 1), fromMe: true);

    _add(
        4,
        'Нигора, добрый день! Подскажите, когда будет расписание на январь?',
        _ago(days: 3, hours: 2),
        fromMe: true);
    _add(4, 'Расписание на январь готово', _ago(days: 3), fromMe: false);

    _add(5, 'Мадина отлично написала контрольную.', _ago(days: 5, hours: 1),
        fromMe: true);
    _add(5, 'Хорошо, спасибо!', _ago(days: 5), fromMe: false);
  }

  /// Все, кому можно написать: администратор, группы и родители учеников групп.
  List<TeacherChatContact> contacts() {
    final out = <TeacherChatContact>[
      const TeacherChatContact(
        chatId: _centerChatId,
        kind: TeacherChatKind.center,
        title: 'Нигора Саидова',
        subtitle: 'администратор центра',
      ),
    ];
    final groups = _groups().toList();
    for (final g in groups) {
      out.add(TeacherChatContact(
        chatId: g.id == _seedGroupId ? _seedGroupChatId : 2000 + g.id,
        kind: TeacherChatKind.group,
        title: g.name,
        subtitle: '',
        groupId: g.id,
        parentsCount: g.students.length,
      ));
    }
    final seen = <int>{};
    for (final g in groups) {
      final groupName = g.name.split(' (').first;
      for (final st in g.students) {
        final named = _namedParents[st.id];
        final chatId = named?.$3 ?? 1000 + st.id;
        if (!seen.add(chatId)) continue;
        out.add(TeacherChatContact(
          chatId: chatId,
          kind: TeacherChatKind.parent,
          title: named?.$1 ?? 'Родитель: ${st.name}',
          subtitle: named != null
              ? '${named.$2} · $groupName'
              : 'родитель ученика · $groupName',
          studentId: st.id,
        ));
      }
    }
    return out;
  }

  /// Чаты, где уже есть сообщения, от новых к старым.
  List<TeacherChatPreview> previews() {
    final out = <TeacherChatPreview>[];
    for (final c in contacts()) {
      final list = _messages[c.chatId];
      if (list == null || list.isEmpty) continue;
      final last = _sorted(list).last;
      out.add(TeacherChatPreview(
        id: c.chatId,
        kind: c.kind,
        title: c.title,
        subtitle: c.subtitle,
        lastMessage: last.text,
        lastAt: last.sentAt,
        unread: _unread[c.chatId] ?? 0,
        parentsCount: c.parentsCount,
        lastFromMe: last.fromMe,
      ));
    }
    out.sort((a, b) {
      final byTime = b.lastAt.compareTo(a.lastAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return out;
  }

  List<TeacherChatMessage> _sorted(List<TeacherChatMessage> list) {
    final copy = [...list];
    copy.sort((a, b) {
      final byTime = a.sentAt.compareTo(b.sentAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return copy;
  }

  void _requireChat(int chatId) {
    if (!contacts().any((c) => c.chatId == chatId)) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Чат не найден');
    }
  }

  List<TeacherChatMessage> messages(int chatId) {
    _requireChat(chatId);
    return _sorted(_messages[chatId] ?? const []);
  }

  /// Добавляет сообщение преподавателя. Тот же [idempotencyKey] в том же чате
  /// возвращает уже сохранённое сообщение и ничего не дублирует.
  TeacherChatMessage send(int chatId, String text, String idempotencyKey) {
    _requireChat(chatId);
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Введите текст сообщения',
        fields: {'text': 'Введите текст сообщения'},
      );
    }
    if (trimmed.length > 2000) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Сообщение слишком длинное',
        fields: {'text': 'Не более 2000 символов'},
      );
    }
    final dedupe = '$chatId|$idempotencyKey';
    final existing = _byKey[dedupe];
    if (existing != null) return existing;
    final msg = TeacherChatMessage(
      id: _nextId++,
      chatId: chatId,
      text: trimmed,
      sentAt: DateTime.now(),
      fromMe: true,
    );
    (_messages[chatId] ??= []).add(msg);
    _byKey[dedupe] = msg;
    return msg;
  }

  /// Отметка прочтения: счётчик непрочитанных чата сбрасывается.
  void markRead(int chatId) {
    _requireChat(chatId);
    _unread[chatId] = 0;
  }
}
