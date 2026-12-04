import 'package:flutter/material.dart';

import '../features/admin/center_admin_shell.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/membership_screen.dart';
import '../features/parent/parent_shell.dart';
import '../features/shared/role_placeholder_screen.dart';
import '../features/student/student_shell.dart';
import '../features/teacher/teacher_shell.dart';
import '../l10n/app_strings.dart';
import '../state/app_state.dart';
import 'theme.dart';

/// Корневой виджет единого мобильного приложения «Линия» (NFR-CLI-020).
/// Маршрутизация зависит от текущего состояния авторизации и выбранной роли.
class LiniyaApp extends StatelessWidget {
  const LiniyaApp({
    super.key,
    required this.appState,
  });

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        final strings = appState.strings;
        return L10n(
          strings: strings,
          child: MaterialApp(
            title: strings.appName,
            debugShowCheckedModeBanner: false,
            theme: buildLiniyaTheme(),
            darkTheme: buildLiniyaDarkTheme(),
            themeMode: appState.themeMode,
            home: _buildHome(),
          ),
        );
      },
    );
  }

  Widget _buildHome() {
    if (appState.needsMembershipSelection) {
      return MembershipScreen(appState: appState);
    }
    final session = appState.session;
    if (session == null) {
      return LoginScreen(appState: appState);
    }
    switch (session.role) {
      case 'teacher':
        return TeacherShell(appState: appState);
      case 'student':
        return StudentShell(appState: appState);
      case 'parent':
        return ParentShell(appState: appState);
      case 'center_admin':
      case 'owner':
        return CenterAdminShell(appState: appState);
      default:
        return RolePlaceholderScreen(appState: appState, session: session);
    }
  }
}

