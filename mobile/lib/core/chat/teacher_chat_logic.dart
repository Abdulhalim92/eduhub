import '../../data/models/teacher_chat_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';

/// Фильтр списка чатов: «Все» (null) или один вид собеседника.
List<TeacherChatPreview> filterChats(
  List<TeacherChatPreview> chats, {
  TeacherChatKind? kind,
  String query = '',
}) {
  final q = query.trim().toLowerCase();
  final list = chats.where((c) {
    if (kind != null && c.kind != kind) return false;
    if (q.isEmpty) return true;
    return c.title.toLowerCase().contains(q) ||
        c.subtitle.toLowerCase().contains(q);
  }).toList();
  // Новые сверху; при равном времени порядок по id, чтобы страницы не «прыгали».
  list.sort((a, b) {
    final byTime = b.lastAt.compareTo(a.lastAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return list;
}

/// Сумма непрочитанных по всем чатам (бейдж у вкладки «Чаты»).
int totalUnread(List<TeacherChatPreview> chats) =>
    chats.fold<int>(0, (sum, c) => sum + c.unread);

/// Подпись времени: сегодня `HH:mm`, вчера «Вчера», в пределах недели день
/// недели, иначе `dd.MM`.
String chatTimeLabel(DateTime at, DateTime now, AppStrings s) {
  DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
  final diff = day(now).difference(day(at)).inDays;
  String two(int v) => v.toString().padLeft(2, '0');
  if (diff <= 0) return '${two(at.hour)}:${two(at.minute)}';
  if (diff == 1) return s.yesterday;
  if (diff < 7) return s.weekdayShort(at.weekday);
  return '${two(at.day)}.${two(at.month)}';
}

/// Подпись у последнего сообщения: «Вы: …» для своих.
String chatLastLine(TeacherChatPreview chat, AppStrings s) =>
    chat.lastFromMe ? '${s.chatYou}: ${chat.lastMessage}' : chat.lastMessage;

/// Чат с обнулённым счётчиком непрочитанных (после открытия переписки).
List<TeacherChatPreview> resetUnread(
        List<TeacherChatPreview> chats, int chatId) =>
    [
      for (final c in chats) c.id == chatId ? c.copyWith(unread: 0) : c,
    ];

/// Элемент ленты переписки: разделитель дня или пузырь сообщения.
sealed class ChatThreadItem {
  const ChatThreadItem();
}

class ChatDayItem extends ChatThreadItem {
  const ChatDayItem(this.day);

  /// Начало дня (без времени).
  final DateTime day;
}

class ChatBubbleItem extends ChatThreadItem {
  const ChatBubbleItem(this.message);

  final TeacherChatMessage message;
}

/// Лента переписки от старых к новым: перед первым сообщением каждого дня стоит
/// разделитель даты. Порядок при равном времени — по id.
List<ChatThreadItem> buildThreadItems(List<TeacherChatMessage> messages) {
  final sorted = [...messages]..sort((a, b) {
      final byTime = a.sentAt.compareTo(b.sentAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  final out = <ChatThreadItem>[];
  DateTime? currentDay;
  for (final m in sorted) {
    final day = DateTime(m.sentAt.year, m.sentAt.month, m.sentAt.day);
    if (currentDay != day) {
      out.add(ChatDayItem(day));
      currentDay = day;
    }
    out.add(ChatBubbleItem(m));
  }
  return out;
}

/// Подпись разделителя дня: «Сегодня», «Вчера» или «14 дек».
String chatDayLabel(DateTime day, DateTime now, AppStrings s) {
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(DateTime(day.year, day.month, day.day)).inDays;
  if (diff == 0) return s.chatToday;
  if (diff == 1) return s.yesterday;
  return '${day.day} ${s.monthShort(day.month)}';
}

/// Время сообщения `HH:mm`.
String chatMessageTime(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

/// Добавляет сообщение в список; сообщение с тем же id (повторный ответ на
/// ту же отправку) не дублируется, а заменяет прежнее.
List<TeacherChatMessage> mergeMessage(
    List<TeacherChatMessage> list, TeacherChatMessage message) {
  final out = [
    for (final m in list)
      if (m.id != message.id) m,
    message
  ];
  out.sort((a, b) {
    final byTime = a.sentAt.compareTo(b.sentAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return out;
}

/// Поиск по списку собеседников (имя или подпись); порядок сохраняется.
List<TeacherChatContact> filterContacts(
  List<TeacherChatContact> contacts,
  String query, {
  TeacherChatKind? kind,
}) {
  final q = query.trim().toLowerCase();
  return [
    for (final c in contacts)
      if ((kind == null || c.kind == kind) &&
          (q.isEmpty ||
              c.title.toLowerCase().contains(q) ||
              c.subtitle.toLowerCase().contains(q)))
        c,
  ];
}

/// Годится ли текст к отправке: не пустой после обрезки пробелов.
bool canSendChatText(String text) => text.trim().isNotEmpty;

/// Подпись под именем собеседника: у группового чата — «Чат группы · N родителей»,
/// у остальных — готовая подпись («мама Нигины · Web Frontend»).
String chatSubtitleText({
  required TeacherChatKind kind,
  required String subtitle,
  required int? parentsCount,
  required AppStrings s,
}) =>
    kind == TeacherChatKind.group
        ? s.groupChatSub(parentsCount ?? 0)
        : subtitle;
