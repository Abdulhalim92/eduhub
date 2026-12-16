import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../shared/profile_avatar.dart';
import '../shared/profile_screen.dart';

/// Круглая кнопка-аватар в мятной шапке кабинета преподавателя: открывает
/// профиль. На аватаре — число приглашений от центров, которые ждут ответа.
class TeacherProfileButton extends StatelessWidget {
  const TeacherProfileButton({super.key, required this.appState, this.shell});

  final AppState appState;
  final TabbedShellController? shell;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final name = appState.effectiveName.isNotEmpty
        ? appState.effectiveName
        : (appState.session?.phone ?? '');
    return LiniyaHeaderButton(
      key: const Key('headerProfile'),
      semanticLabel: s.tabProfile,
      badge: appState.pendingStaffInvitationsCount,
      onPressed: () => openTeacherProfile(context, appState, shell: shell),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: context.accent, width: 1.5),
        ),
        child: ProfileAvatar(
          profile: appState.profile,
          fallbackName: name,
          radius: 19.5,
        ),
      ),
    );
  }
}

/// Открывает профиль преподавателя обычным экраном внутри вкладки: мятная
/// шапка с кнопкой «назад», нижнее меню остаётся видно.
Future<void> openTeacherProfile(
  BuildContext context,
  AppState app, {
  TabbedShellController? shell,
}) =>
    pushInTab<void>(
      context,
      (_) => Scaffold(
        body: ProfileScreen(appState: app, shell: shell, showBack: true),
      ),
    );
