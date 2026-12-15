/// Вид собеседника в списке чатов преподавателя.
enum TeacherChatKind {
  /// Личная переписка с родителем ученика.
  parent,

  /// Общий чат группы (родители группы).
  group,

  /// Администрация центра.
  center,
}

/// Строка списка чатов преподавателя (превью последней переписки).
///
/// Телефоны родителей в модели нет намеренно: преподаватель их не видит
/// (`01-roles.md`). Серверного эндпоинта чатов пока нет, поэтому HTTP-репозиторий
/// возвращает `ApiException.notAvailable`.
class TeacherChatPreview {
  const TeacherChatPreview({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.lastMessage,
    required this.lastAt,
    this.unread = 0,
    this.parentsCount,
    this.lastFromMe = false,
  });

  final int id;
  final TeacherChatKind kind;

  /// Имя родителя, название группы или администратора.
  final String title;

  /// Уточнение: «мама Нигины · Web Frontend», «администратор центра».
  /// У группового чата пусто: подпись строится из [parentsCount] на языке интерфейса.
  final String subtitle;
  final String lastMessage;
  final DateTime lastAt;
  final int unread;

  /// Сколько родителей в чате группы (только для [TeacherChatKind.group]).
  final int? parentsCount;

  /// Последнее сообщение написал сам преподаватель (в списке: «Вы: …»).
  final bool lastFromMe;

  TeacherChatPreview copyWith({int? unread}) => TeacherChatPreview(
        id: id,
        kind: kind,
        title: title,
        subtitle: subtitle,
        lastMessage: lastMessage,
        lastAt: lastAt,
        unread: unread ?? this.unread,
        parentsCount: parentsCount,
        lastFromMe: lastFromMe,
      );
}

/// Сообщение в переписке преподавателя. Текст не логируется.
class TeacherChatMessage {
  const TeacherChatMessage({
    required this.id,
    required this.chatId,
    required this.text,
    required this.sentAt,
    required this.fromMe,
  });

  final int id;
  final int chatId;
  final String text;
  final DateTime sentAt;

  /// true — написал преподаватель, false — собеседник.
  final bool fromMe;
}

/// Собеседник, которому преподаватель может написать: группа, родитель ученика
/// из его групп или администратор центра. Телефона в модели нет намеренно
/// (общение идёт внутри приложения, LRN-TCH-040). [chatId] известен заранее:
/// чат появляется в списке после первого сообщения.
class TeacherChatContact {
  const TeacherChatContact({
    required this.chatId,
    required this.kind,
    required this.title,
    required this.subtitle,
    this.groupId,
    this.studentId,
    this.parentsCount,
  });

  final int chatId;
  final TeacherChatKind kind;
  final String title;
  final String subtitle;

  /// Группа чата группы.
  final int? groupId;

  /// Ученик, чьему родителю адресован чат.
  final int? studentId;
  final int? parentsCount;
}
