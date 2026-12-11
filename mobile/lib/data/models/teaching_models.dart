import 'auth_models.dart';
import 'journal_models.dart';

/// Центр, где преподаватель работает: членство сессии и (лениво) филиалы центра.
class Workplace {
  const Workplace({required this.membership, this.branches});

  final Membership membership;

  /// null — филиалы ещё не загружены.
  final List<BranchPoint>? branches;

  int get centerId => membership.tenantId;
}

/// Группы одного центра. [error] заполнен, если центр не удалось загрузить
/// (остальные центры при этом показываются).
class CenterGroups {
  const CenterGroups({
    required this.centerId,
    required this.centerName,
    this.groups = const [],
    this.error,
  });

  final int centerId;
  final String centerName;
  final List<TeacherGroup> groups;
  final Object? error;
}

/// Занятие преподавателя с привязкой к учебному центру для единого календаря расписания.
class CenterLessonSlot {
  const CenterLessonSlot({
    required this.centerId,
    required this.centerName,
    required this.slot,
  });

  final int centerId;
  final String centerName;
  final LessonSlot slot;
}

