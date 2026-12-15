import 'package:flutter/material.dart';

import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../data/models/auth_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import '../shared/notifications_sheet.dart';
import '../shared/profile_screen.dart';
import '../../core/chat/teacher_chat_logic.dart';
import 'center_switcher.dart';
import 'chats_screen.dart';
import 'groups_screen.dart';
import 'materials_screen.dart';
import 'teacher_tabs.dart';
import 'today_screen.dart';

/// Главный контейнер контура Преподавателя: «Мой день», «Группы», «Чаты»,
/// «Материалы», «Профиль» + Центр уведомлений.
class TeacherShell extends StatefulWidget {
  const TeacherShell({super.key, required this.appState});

  final AppState appState;

  @override
  State<TeacherShell> createState() => _TeacherShellState();
}

class _TeacherShellState extends State<TeacherShell> {
  AppState get _app => widget.appState;

  /// Один контроллер на всё время жизни оболочки: после смены центра новая
  /// `TabbedShell` подключается к нему же, и уведомление может сменить вкладку.
  final TabbedShellController _shell = TabbedShellController();

  /// Вкладка, которую нужно открыть в оболочке нового центра: после смены центра
  /// преподаватель остаётся там, где был (например, в «Материалах»).
  int _resumeTab = 0;
  int? _shellTenant;

  /// Непрочитанные чаты для бейджа вкладки «Чаты».
  final ValueNotifier<int> _chatUnread = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _loadChatUnread();
  }

  @override
  void dispose() {
    _chatUnread.dispose();
    super.dispose();
  }

  /// Бейдж нужен до первого открытия вкладки. Ошибка (нет эндпоинта, офлайн) — без бейджа.
  Future<void> _loadChatUnread() async {
    try {
      final list = await _app.listTeacherChats();
      if (mounted) _chatUnread.value = totalUnread(list);
    } catch (_) {
      if (mounted) _chatUnread.value = 0;
    }
  }

  /// Корень вкладки пересобирается при изменении AppState: вложенный Navigator
  /// не перестраивает корневой маршрут при пересборке родителя.
  WidgetBuilder _root(Widget Function() screen) =>
      (_) => AnimatedBuilder(animation: _app, builder: (_, __) => screen());

  PreferredSizeWidget? _appBar(BuildContext context, int index) {
    final s = L10n.of(context);
    final sess = _app.session!;
    // Все вкладки («Мой день», «Группы», «Чаты», «Материалы», «Профиль») рисуют
    // собственную мятную шапку внутри экрана.
    if (index == kTeacherTabToday ||
        index == kTeacherTabGroups ||
        index == kTeacherTabChats ||
        index == kTeacherTabMaterials ||
        index == kTeacherTabProfile) {
      return null;
    }
    final titles = {
      kTeacherTabProfile: s.tabProfile,
    };
    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titles[index] ?? '',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          _centerLine(context, s, sess),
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
          onOpen: () => showNotificationsSheet(context, _app, shell: _shell),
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

  /// Подзаголовок шапки. Если центров несколько, название центра — кнопка выбора центра.
  Widget _centerLine(BuildContext context, AppStrings s, MobileSession sess) {
    final style = TextStyle(
      fontSize: 12,
      color: context.onHeaderMuted,
      fontWeight: FontWeight.w400,
    );
    final multi = _app.centersForRole('teacher').length > 1;
    if (!multi) {
      return Text('${sess.tenantName} · ${s.roleName(sess.role)}', style: style);
    }
    return InkWell(
      key: const Key('centerSwitcher'),
      onTap: () => showCenterSwitcherSheet(context, _app),
      borderRadius: BorderRadius.circular(6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              '${sess.tenantName} · ${s.roleName(sess.role)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          Icon(Icons.arrow_drop_down, size: 18, color: context.onHeaderMuted),
        ],
      ),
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
              style: TextStyle(color: context.dangerFg),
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
    final tenant = _app.session!.tenantId;
    if (_shellTenant != null && _shellTenant != tenant) {
      // Прежняя оболочка ещё подключена к контроллеру: читаем её вкладку до замены.
      _resumeTab = _shell.index ?? _resumeTab;
    }
    _shellTenant = tenant;
    return TabbedShell(
      // Другой центр или роль = другая оболочка: внутренняя история не переносится.
      key: ValueKey('teacher-$tenant'),
      initialIndex: _resumeTab,
      resetOnSelect: true,
      rootAppBarBuilder: _appBar,
      controller: _shell,
      overlay: _errorOverlay(s),
      tabs: [
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.calendar_today_outlined),
            selectedIcon: const Icon(Icons.calendar_today),
            label: s.tabMyDay,
          ),
          rootBuilder: _root(() => TodayScreen(appState: _app, shell: _shell)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.groups_outlined),
            selectedIcon: const Icon(Icons.groups),
            label: s.tabGroups,
          ),
          rootBuilder: _root(() => GroupsScreen(appState: _app, shell: _shell)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: _chatIcon(Icons.chat_bubble_outline),
            selectedIcon: _chatIcon(Icons.chat_bubble),
            label: s.tabChats,
          ),
          rootBuilder: _root(() => TeacherChatsScreen(
                appState: _app,
                shell: _shell,
                onUnreadChanged: (n) => _chatUnread.value = n,
              )),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.folder_copy_outlined),
            selectedIcon: const Icon(Icons.folder_copy),
            label: s.tabMaterials,
          ),
          rootBuilder: _root(() => MaterialsScreen(
                appState: _app,
                embeddedInShell: true,
                shell: _shell,
              )),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: s.tabProfile,
          ),
          rootBuilder: _root(() => ProfileScreen(appState: _app, shell: _shell)),
        ),
      ],
    );
  }

  /// Значок вкладки «Чаты» со счётчиком непрочитанных.
  Widget _chatIcon(IconData icon) => ValueListenableBuilder<int>(
        valueListenable: _chatUnread,
        builder: (_, unread, __) => Badge(
          key: const Key('chatsTabBadge'),
          isLabelVisible: unread > 0,
          label: Text('$unread'),
          child: Icon(icon),
        ),
      );
}
