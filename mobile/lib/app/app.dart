import 'package:flutter/material.dart';

import '../features/auth/login_screen.dart';
import '../features/auth/membership_screen.dart';
import '../features/shared/role_placeholder_screen.dart';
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
    if (session.role == 'teacher') {
      return TeacherShell(appState: appState);
    }
    return RolePlaceholderScreen(appState: appState, session: session);
  }
}
