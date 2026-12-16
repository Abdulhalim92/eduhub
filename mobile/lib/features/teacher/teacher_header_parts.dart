import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../data/models/auth_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../shared/notifications_sheet.dart';
import 'center_switcher.dart';
import 'schedule_calendar_screen.dart';
import 'teacher_profile_button.dart';

/// Действия справа в мятной шапке: «в очереди N» (офлайн), индикатор загрузки
/// кабинета, календарь, колокольчик уведомлений со счётчиком и аватар (вход в
/// профиль, [showProfile]). Слушает [AppState].
class TeacherHeaderActions extends StatelessWidget {
  const TeacherHeaderActions({
    super.key,
    required this.appState,
    this.shell,
    this.showProfile = true,
  });

  final AppState appState;
  final TabbedShellController? shell;

  /// Кнопка-аватар профиля; на самом экране профиля она не нужна.
  final bool showProfile;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (appState.pendingOutboxCount > 0)
            Tooltip(
              message: s.pendingOpsTooltip,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                // Компактно (значок и число), чтобы три значка шапки помещались
                // на 360 px; полная подпись «В очереди: N» — в семантике.
                child: Semantics(
                  button: true,
                  label: s.pendingOpsLabel(appState.pendingOutboxCount),
                  excludeSemantics: true,
                  child: ActionChip(
                    key: const Key('headerOutbox'),
                    avatar: const Icon(Icons.cloud_upload_outlined, size: 16),
                    label: Text(
                      '${appState.pendingOutboxCount}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    onPressed: appState.flushOutbox,
                  ),
                ),
              ),
            ),
          if (appState.isLoadingTeacherData)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.onHeader,
                ),
              ),
            ),
          LiniyaHeaderButton(
            key: const Key('headerCalendar'),
            icon: Icons.calendar_month_outlined,
            semanticLabel: s.calendarTitle,
            onPressed: () => pushInTab<void>(
              context,
              (_) => ScheduleCalendarScreen(appState: appState),
            ),
          ),
          const SizedBox(width: 8),
          LiniyaHeaderButton(
            key: const Key('headerBell'),
            icon: Icons.notifications_outlined,
            semanticLabel: s.notificationsTitle,
            badge: appState.unreadNotificationsCount,
            onPressed: () =>
                showNotificationsSheet(context, appState, shell: shell),
          ),
          if (showProfile) ...[
            const SizedBox(width: 8),
            TeacherProfileButton(appState: appState, shell: shell),
          ],
        ],
      ),
    );
  }
}

/// Подзаголовок мятной шапки: «текст · Центр · Роль». Если у преподавателя
/// несколько центров, название центра — кнопка выбора центра.
class TeacherCenterSubtitle extends StatelessWidget {
  const TeacherCenterSubtitle({
    super.key,
    required this.appState,
    this.prefix,
  });

  final AppState appState;

  /// Текст перед названием центра (например, дата).
  final String? prefix;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final MobileSession? sess = appState.session;
    if (sess == null) return const SizedBox.shrink();
    final style = TextStyle(
      fontSize: 13,
      height: 1.3,
      color: context.onHeaderMuted,
    );
    final centerText = prefix == null
        ? '${sess.tenantName} · ${s.roleName(sess.role)}'
        : '$prefix · ${sess.tenantName}';
    final multi = appState.centersForRole('teacher').length > 1;
    if (!multi) {
      return Text(centerText,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    }
    return InkWell(
      key: const Key('centerSwitcher'),
      onTap: () => showCenterSwitcherSheet(context, appState),
      borderRadius: BorderRadius.circular(6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(centerText,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
          ),
          Icon(Icons.arrow_drop_down, size: 18, color: context.onHeaderMuted),
        ],
      ),
    );
  }
}
