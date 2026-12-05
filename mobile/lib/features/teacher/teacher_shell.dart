import 'package:flutter/material.dart';

import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../shared/notifications_sheet.dart';
import '../shared/profile_screen.dart';
import 'groups_screen.dart';
import 'salary_screen.dart';
import 'materials_screen.dart';
import 'today_screen.dart';

/// Главный контейнер контура Преподавателя (5 вкладок + Центр уведомлений).
class TeacherShell extends StatefulWidget {
  const TeacherShell({super.key, required this.appState});

  final AppState appState;

  @override
  State<TeacherShell> createState() => _TeacherShellState();
}

class _TeacherShellState extends State<TeacherShell> {
  AppState get _app => widget.appState;

  /// Корень вкладки пересобирается при изменении AppState: вложенный Navigator
  /// не перестраивает корневой маршрут при пересборке родителя.
  WidgetBuilder _root(Widget Function() screen) =>
      (_) => AnimatedBuilder(animation: _app, builder: (_, __) => screen());

  PreferredSizeWidget _appBar(BuildContext context, int index) {
    final s = L10n.of(context);
    final sess = _app.session!;
    final titles = [
      s.tabToday,
      s.tabGroups,
      s.tabMaterials,
      s.tabSalary,
      s.tabProfile,
    ];
    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titles[index],
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          Text(
            '${sess.tenantName} · ${s.roleName(sess.role)}',
            style: TextStyle(
              fontSize: 12,
              color: context.onHeaderMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
      actions: [
        if (_app.pendingOutboxCount > 0)
          Tooltip(
            message: s.pendingOpsTooltip,
            child: TextButton.icon(
              onPressed: _app.flushOutbox,
              style: TextButton.styleFrom(
                foregroundColor: context.onHeader,
                minimumSize: const Size(40, 36),
              ),
              icon: const Icon(Icons.cloud_upload_outlined, size: 18),
              label: Text(
                s.pendingOpsLabel(_app.pendingOutboxCount),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        NotificationsBellButton(
          appState: _app,
          onOpen: () => showNotificationsSheet(context, _app),
        ),
        if (_app.isLoadingTeacherData)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.onHeader,
                ),
              ),
            ),
          )
        else
          IconButton(
            onPressed: _app.refreshTeacherWorkspace,
            icon: const Icon(Icons.refresh),
            tooltip: s.retry,
          ),
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: TextButton(
            onPressed: _app.toggleLocale,
            style: TextButton.styleFrom(
              foregroundColor: context.onHeader,
              minimumSize: const Size(40, 36),
            ),
            child: Text(
              switch (_app.locale) {
                AppLocale.ru => 'RU',
                AppLocale.tg => 'TJ',
                AppLocale.en => 'EN',
              },
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  Widget? _errorOverlay(AppStrings s) {
    if (_app.teacherDataError == null || _app.groups.isNotEmpty) return null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _app.teacherDataError!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: LiniyaColors.red700),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _app.refreshTeacherWorkspace,
              child: Text(s.retry),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return TabbedShell(
      // Другой центр или роль = другая оболочка: внутренняя история не переносится.
      key: ValueKey('teacher-${_app.session!.tenantId}'),
      rootAppBarBuilder: _appBar,
      overlay: _errorOverlay(s),
      tabs: [
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.today_outlined),
            selectedIcon: const Icon(Icons.today),
            label: s.tabToday,
          ),
          rootBuilder: _root(() => TodayScreen(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.groups_outlined),
            selectedIcon: const Icon(Icons.groups),
            label: s.tabGroups,
          ),
          rootBuilder: _root(() => GroupsScreen(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.folder_copy_outlined),
            selectedIcon: const Icon(Icons.folder_copy),
            label: s.tabMaterials,
          ),
          rootBuilder: _root(() => MaterialsScreen(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: const Icon(Icons.account_balance_wallet),
            label: s.tabSalary,
          ),
          rootBuilder: _root(() => SalaryScreen(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: s.tabProfile,
          ),
          rootBuilder: _root(() => ProfileScreen(appState: _app)),
        ),
      ],
    );
  }
}
