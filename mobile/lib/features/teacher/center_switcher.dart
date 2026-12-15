import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Центры, где аккаунт работает преподавателем (по одному на центр).
List<String> teacherCenterNames(AppState app) =>
    [for (final m in app.centersForRole('teacher')) m.tenantName];

/// Переключает активный центр и сообщает результат. Ошибка показывается, сессия остаётся прежней.
Future<void> switchCenterWithFeedback(
  BuildContext context,
  AppState app,
  int tenantId,
) async {
  final s = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await app.switchTeacherCenter(tenantId);
    final name = app.session?.tenantName ?? '';
    messenger.showSnackBar(SnackBar(content: Text(s.centerSwitchedTo(name))));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
  }
}

/// Нижний лист выбора центра преподавателя. Открывается из шапки с любого экрана.
Future<void> showCenterSwitcherSheet(BuildContext context, AppState app) {
  final s = L10n.of(context);
  final centers = app.centersForRole('teacher');
  final currentId = app.session?.tenantId;
  return showModalBottomSheet<void>(
    context: context,
    // Поверх всей оболочки: лист не должен зависеть от навигатора вкладки.
    useRootNavigator: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              s.chooseCenterTitle,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          for (final c in centers)
            ListTile(
              key: Key('switch-center-${c.tenantId}'),
              leading: const Icon(Icons.apartment_outlined),
              title: Text(c.tenantName),
              subtitle: c.tenantId == currentId
                  ? Text(
                      s.workplaceCurrent,
                      style: TextStyle(
                        color: ctx.successFg,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  : null,
              trailing: c.tenantId == currentId
                  ? Icon(Icons.check_circle, color: ctx.successFg)
                  : null,
              onTap: () {
                Navigator.of(ctx).pop();
                if (c.tenantId != currentId) {
                  switchCenterWithFeedback(context, app, c.tenantId);
                }
              },
            ),
        ],
      ),
    ),
  );
}
