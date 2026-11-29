import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models/auth_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Контур для ролей Ученик и Родитель внутри единого приложения (NFR-CLI-020).
/// В текущем релизе полностью реализован контур Преподавателя; здесь показана точка расширения
/// и быстрое переключение обратно на роль Преподавателя.
class RolePlaceholderScreen extends StatelessWidget {
  const RolePlaceholderScreen({
    super.key,
    required this.appState,
    required this.session,
  });

  final AppState appState;
  final MobileSession session;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final isParent = session.role == 'parent';

    return Scaffold(
      appBar: AppBar(
        title: Text('${session.tenantName} · ${s.roleName(session.role)}'),
        actions: [
          IconButton(
            onPressed: appState.logout,
            icon: const Icon(Icons.logout),
            tooltip: s.logout,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: LiniyaColors.brandSubtle,
                        child: Icon(
                          isParent
                              ? Icons.family_restroom_outlined
                              : Icons.backpack_outlined,
                          size: 32,
                          color: LiniyaColors.brandDark,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '${s.roleName(session.role)} — ${session.tenantName}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: LiniyaColors.heading,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        isParent
                            ? 'По NFR-CLI-010 / LRN-PRN-020 кабинет родителя на первом этапе запускается через Telegram-бот и Mini App, а затем подключается в это единое приложение (дети, долги, баллы, каталог на карте).'
                            : 'По LRN-PRN-030 здесь размещается кабинет ученика (единое расписание, тесты, баллы и история достижений). В этом релизе полностью активен контур Преподавателя.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: LiniyaColors.slate500,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (session.memberships.length > 1)
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: appState.beginMembershipSwitch,
                            icon: const Icon(Icons.swap_horiz),
                            label: Text(s.switchRole),
                          ),
                        ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: appState.logout,
                          icon: const Icon(Icons.logout),
                          label: Text(s.logout),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
