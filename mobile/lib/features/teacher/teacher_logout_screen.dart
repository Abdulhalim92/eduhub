import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';

/// Подтверждение выхода (эскиз Logout): «Остаться» возвращает в профиль,
/// «Выйти» завершает сеанс. Неотправленные отметки остаются в очереди на
/// устройстве и уходят при следующем входе.
class TeacherLogoutScreen extends StatelessWidget {
  const TeacherLogoutScreen({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final pending = appState.pendingOutboxCount;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.logoutConfirm,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                          color: context.warningBg, shape: BoxShape.circle),
                      child: Icon(Icons.person_outline_rounded,
                          size: 40, color: context.warningFg),
                    ),
                    const SizedBox(height: 14),
                    Text(s.logoutQuestion,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: context.ink)),
                    const SizedBox(height: 10),
                    Text(s.logoutBodySaved,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 14,
                            height: 1.4,
                            color: context.inkSubtle)),
                    if (pending > 0) ...[
                      const SizedBox(height: 8),
                      Text(s.logoutPendingNote(pending),
                          key: const Key('logoutPending'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: context.warningFg)),
                    ],
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: LiniyaButton.secondary(
                      key: const Key('logoutStay'),
                      label: s.logoutStay,
                      expanded: true,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LiniyaButton(
                      key: const Key('logoutConfirm'),
                      label: s.logoutConfirm,
                      expanded: true,
                      onPressed: appState.logout,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
