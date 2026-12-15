/// Настройки уведомлений преподавателя: какие темы показывать. Хранятся локально
/// по аккаунту (`AppPreferences`); серверного эндпоинта настроек пока нет.
library;

enum TeacherNotifTopic {
  lessonStart('lesson_start'),
  unmarkedLesson('unmarked_lesson'),
  parentMessages('parent_messages'),
  reviewWork('review_work'),
  payroll('payroll'),
  invitations('invitations');

  const TeacherNotifTopic(this.key);
  final String key;

  /// По умолчанию включено всё, кроме сообщений о ведомости.
  bool get defaultOn => this != TeacherNotifTopic.payroll;
}

class TeacherNotificationPrefs {
  const TeacherNotificationPrefs([this._overrides = const {}]);

  final Map<TeacherNotifTopic, bool> _overrides;

  bool isOn(TeacherNotifTopic t) => _overrides[t] ?? t.defaultOn;

  TeacherNotificationPrefs withTopic(TeacherNotifTopic t, bool on) =>
      TeacherNotificationPrefs({..._overrides, t: on});

  Map<String, dynamic> toJson() => {
        for (final t in TeacherNotifTopic.values) t.key: isOn(t),
      };

  factory TeacherNotificationPrefs.fromJson(Map<String, dynamic> json) =>
      TeacherNotificationPrefs({
        for (final t in TeacherNotifTopic.values)
          if (json[t.key] is bool) t: json[t.key] as bool,
      });
}
