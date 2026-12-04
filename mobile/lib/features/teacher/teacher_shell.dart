import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../shared/notifications_sheet.dart';
import '../shared/profile_screen.dart';
import 'groups_screen.dart';
import 'salary_screen.dart';
import 'tests_screen.dart';
import 'today_screen.dart';

/// Главный контейнер контура Преподавателя (5 вкладок + Центр уведомлений).
class TeacherShell extends StatefulWidget {
  const TeacherShell({super.key, required this.appState});

  final AppState appState;

  @override
  State<TeacherShell> createState() => _TeacherShellState();
}

class _TeacherShellState extends State<TeacherShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final sess = widget.appState.session!;

    final titles = [
      s.tabToday,
      s.tabGroups,
      s.tabTests,
      s.tabSalary,
      s.tabProfile,
    ];

    final pages = [
      TodayScreen(appState: widget.appState),
      GroupsScreen(appState: widget.appState),
      TestsScreen(appState: widget.appState),
      SalaryScreen(appState: widget.appState),
      ProfileScreen(appState: widget.appState),
    ];

    return AdaptiveScaffoldShell(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titles[_index],
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              '${sess.tenantName} · ${s.roleName(sess.role)}',
              style: const TextStyle(
                fontSize: 12,
                color: LiniyaColors.slate200,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          NotificationsBellButton(
            appState: widget.appState,
            onOpen: () => showNotificationsSheet(context, widget.appState),
          ),
          if (widget.appState.isLoadingTeacherData)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
              ),
            )
          else
            IconButton(
              onPressed: widget.appState.refreshTeacherWorkspace,
              icon: const Icon(Icons.refresh),
              tooltip: s.retry,
            ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: TextButton(
              onPressed: widget.appState.toggleLocale,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                minimumSize: const Size(40, 36),
              ),
              child: Text(
                switch (widget.appState.locale) {
                  AppLocale.ru => 'RU',
                  AppLocale.tg => 'TJ',
                  AppLocale.en => 'EN',
                },
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      body: widget.appState.teacherDataError != null &&
              widget.appState.groups.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.appState.teacherDataError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: LiniyaColors.red700),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: widget.appState.refreshTeacherWorkspace,
                      child: Text(s.retry),
                    ),
                  ],
                ),
              ),
            )
          : IndexedStack(
              index: _index,
              children: pages,
            ),
      selectedIndex: _index,
      onDestinationSelected: (i) => setState(() => _index = i),
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.today_outlined),
          selectedIcon: const Icon(Icons.today),
          label: s.tabToday,
        ),
        NavigationDestination(
          icon: const Icon(Icons.groups_outlined),
          selectedIcon: const Icon(Icons.groups),
          label: s.tabGroups,
        ),
        NavigationDestination(
          icon: const Icon(Icons.quiz_outlined),
          selectedIcon: const Icon(Icons.quiz),
          label: s.tabTests,
        ),
        NavigationDestination(
          icon: const Icon(Icons.account_balance_wallet_outlined),
          selectedIcon: const Icon(Icons.account_balance_wallet),
          label: s.tabSalary,
        ),
        NavigationDestination(
          icon: const Icon(Icons.person_outline),
          selectedIcon: const Icon(Icons.person),
          label: s.tabProfile,
        ),
      ],
    );
  }
}
