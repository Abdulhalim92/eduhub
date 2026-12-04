import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Вкладка «Профиль»: данные аккаунта, переключение роли/центра (NFR-CLI-020), язык RU/TJ, режим API.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final sess = appState.session!;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: LiniyaColors.brand,
                  child: Text(
                    sess.name.isNotEmpty ? sess.name[0].toUpperCase() : 'У',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sess.name.isEmpty ? sess.phone : sess.name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: LiniyaColors.heading,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sess.phone,
                        style: const TextStyle(
                          fontSize: 13,
                          color: LiniyaColors.slate500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: LiniyaColors.emerald50,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${s.roleName(sess.role)} · ${sess.tenantName}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: LiniyaColors.emerald800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              if (sess.memberships.length > 1) ...[
                ListTile(
                  leading: const Icon(Icons.swap_horiz, color: LiniyaColors.brand),
                  title: Text(s.switchRole),
                  subtitle: Text('${sess.memberships.length} ролей / центров'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: appState.beginMembershipSwitch,
                ),
                const Divider(height: 1),
              ],
              ListTile(
                leading: const Icon(Icons.language, color: LiniyaColors.brand),
                title: Text(s.languageLabel),
                trailing: SegmentedButton<AppLocale>(
                  segments: const [
                    ButtonSegment(value: AppLocale.ru, label: Text('RU')),
                    ButtonSegment(value: AppLocale.tg, label: Text('TJ')),
                  ],
                  selected: {appState.locale},
                  onSelectionChanged: (sel) => appState.setLocale(sel.first),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  appState.mode == DataMode.mock
                      ? Icons.science_outlined
                      : Icons.cloud_done_outlined,
                  color: LiniyaColors.brand,
                ),
                title: Text(s.dataModeLabel),
                subtitle: Text(
                  appState.mode == DataMode.mock
                      ? 'Mock (локальные демо-данные)'
                      : 'API: ${appState.baseUrl}',
                ),
                trailing: TextButton(
                  onPressed: () {
                    final next = appState.mode == DataMode.mock
                        ? DataMode.api
                        : DataMode.mock;
                    appState.configureDataSource(next);
                  },
                  child: Text(
                    appState.mode == DataMode.mock ? 'API' : 'Mock',
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: appState.logout,
          style: OutlinedButton.styleFrom(
            foregroundColor: LiniyaColors.red700,
            side: const BorderSide(color: LiniyaColors.red200),
          ),
          icon: const Icon(Icons.logout),
          label: Text(s.logout),
        ),
      ],
    );
  }
}
