import 'package:flutter/material.dart';

import '../../app/tabbed_shell.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../teacher/groups_screen.dart';
import '../teacher/lesson_journal_screen.dart';
import '../teacher/review_queue_screen.dart';
import '../teacher/salary_income_screen.dart';
import '../teacher/teacher_tabs.dart';
import 'staff_invitations_screen.dart';

/// Открывает экран внутри вкладки оболочки (нижнее меню остаётся видно); если
/// оболочки нет (тесты, нестандартный вход) — поверх переданного навигатора.
Future<void> _open<T>(
  TabbedShellController? shell,
  NavigatorState navigator,
  WidgetBuilder builder,
) async {
  final pushed = shell?.push<T>(builder);
  if (pushed != null) {
    await pushed;
    return;
  }
  await navigator.push(MaterialPageRoute<T>(builder: builder));
}

/// Переход по нажатию на уведомление (SYS-NTF-010).
///
/// Правила:
/// * уведомление всегда помечается прочитанным;
/// * без `targetKind` переходить некуда: только отметка;
/// * приглашение открывается у любой роли и без смены центра (приглашает чужой центр);
/// * остальные цели относятся к кабинету преподавателя; если уведомление из другого
///   центра, где у аккаунта есть роль преподавателя, центр переключается;
/// * сущность не найдена или недоступна — сообщение, а не пустой экран.
///
/// Навигатор и мессенджер берутся заранее: шторка закрывается до перехода, а смена
/// центра пересобирает оболочку.
Future<void> openNotificationTarget({
  required AppState app,
  required AppNotification notification,
  required NavigatorState navigator,
  required ScaffoldMessengerState messenger,
  required AppStrings strings,
  TabbedShellController? shell,
}) async {
  final n = notification;
  if (!n.read) {
    app.markNotificationRead(n.id);
  }
  if (!n.hasTarget) return;

  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));

  if (n.targetKind == 'invitation') {
    await navigator.push(MaterialPageRoute<void>(
      builder: (_) => StaffInvitationsScreen(appState: app),
    ));
    return;
  }

  final sess = app.session;
  if (sess == null || sess.role != 'teacher') return;

  try {
    final centerId = n.centerId;
    if (centerId != null && centerId != sess.tenantId) {
      final canSwitch = app.centersForRole('teacher').any((m) => m.tenantId == centerId);
      if (!canSwitch) {
        say(strings.notificationNoCenterAccess);
        return;
      }
      await app.switchTeacherCenter(centerId);
      say(strings.centerSwitchedTo(app.session?.tenantName ?? ''));
      // Новая оболочка подключает контроллер вкладок в первом кадре.
      await WidgetsBinding.instance.endOfFrame;
    }

    switch (n.targetKind) {
      case 'schedule':
        shell?.goTo(kTeacherTabToday);
      case 'materials':
        shell?.goTo(kTeacherTabMaterials);
      case 'salary':
        // Зарплата — вкладка «Доходы» (ведомость текущего месяца).
        if (shell != null) {
          shell.goTo(kTeacherTabIncome);
        } else {
          await navigator.push(MaterialPageRoute<void>(
            builder: (_) => SalaryIncomeScreen(appState: app),
          ));
        }
      case 'group':
        final matched = app.groups.where((g) => g.id == n.targetId);
        if (matched.isEmpty) {
          say(strings.notificationTargetGone);
          return;
        }
        shell?.goTo(kTeacherTabGroups);
        await _open<void>(
          shell,
          navigator,
          (_) => GroupDetailScreen(
            appState: app,
            group: matched.first,
            shell: shell,
          ),
        );
      case 'review_queue':
        shell?.goTo(kTeacherTabToday);
        await _open<void>(
          shell,
          navigator,
          (_) => ReviewQueueScreen(appState: app),
        );
      case 'lesson':
        final id = n.targetId;
        if (id == null) {
          say(strings.notificationTargetGone);
          return;
        }
        final detail = await app.loadLessonDetail(id);
        final matched = app.groups.where((g) => g.id == detail.lesson.groupId);
        final group = matched.isNotEmpty ? matched.first : null;
        shell?.goTo(kTeacherTabToday);
        await _open<void>(
          shell,
          navigator,
          (_) => LessonJournalScreen(
            appState: app,
            initialDetail: detail,
            groupName: group?.name ?? '',
            courseName: group?.course ?? '',
            gradeScale: group?.gradeScale ?? 5,
          ),
        );
      default:
        break;
    }
  } catch (e) {
    say(formatUserError(e, strings));
  }
}
