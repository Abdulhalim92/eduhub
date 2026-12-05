import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/auth_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../teacher/workplaces_screen.dart';
import 'notifications_sheet.dart';

/// Вкладка «Профиль»: данные аккаунта, тема оформления, безопасность (пароль и сеансы), переключение роли/центра (NFR-CLI-020), язык RU/TJ, режим API.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.appState});

  final AppState appState;

  Future<void> _openChangePasswordDialog(BuildContext context) async {
    final s = L10n.of(context);
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _ChangePasswordDialog(appState: appState),
    );
    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr('Пароль успешно изменён', 'Рамз бо муваффақият иваз карда шуд'),
          ),
        ),
      );
    }
  }

  Future<void> _openSessionsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ActiveSessionsSheet(appState: appState),
    );
  }

  Future<void> _openDataSourceDialog(BuildContext context) async {
    final s = L10n.of(context);
    final ctrl = TextEditingController(text: appState.baseUrl);
    var mode = appState.mode;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(s.dataModeLabel),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<DataMode>(
                segments: const [
                  ButtonSegment(
                    value: DataMode.mock,
                    icon: Icon(Icons.science_outlined),
                    label: Text('Mock'),
                  ),
                  ButtonSegment(
                    value: DataMode.api,
                    icon: Icon(Icons.cloud_outlined),
                    label: Text('API'),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (sel) => setDlg(() => mode = sel.first),
              ),
              if (mode == DataMode.api) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  decoration: const InputDecoration(
                    labelText: 'API Base URL',
                    hintText: 'http://10.0.2.2:8080',
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
            ElevatedButton(
              onPressed: () {
                appState.configureDataSource(mode, baseUrl: ctrl.text);
                Navigator.pop(ctx);
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final sess = appState.session!;
    final unread = appState.unreadNotificationsCount;
    final cs = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SummaryPanel(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: LiniyaColors.brandLight,
                child: Text(
                  sess.name.isNotEmpty ? sess.name[0].toUpperCase() : 'У',
                  style: const TextStyle(
                    color: LiniyaColors.brandDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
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
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sess.phone,
                      style: TextStyle(
                        fontSize: 13,
                        color: context.inkSubtle,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.isDark
                            ? LiniyaColors.darkInfoBg
                            : LiniyaColors.brandSubtle,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${s.roleName(sess.role)} · ${sess.tenantName}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: context.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (sess.mustChangePassword) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: LiniyaColors.amber50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: LiniyaColors.amber200),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: LiniyaColors.amber700),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Рекомендуется сменить временный пароль',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: LiniyaColors.amber700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _openChangePasswordDialog(context),
                  child: Text(s.changePassword),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        Card(
          child: Column(
            children: [
              if (sess.memberships.length > 1) ...[
                ListTile(
                  leading: Icon(Icons.swap_horiz, color: cs.primary),
                  title: Text(s.switchRole),
                  subtitle: Text('${sess.memberships.length} ролей / центров'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: appState.beginMembershipSwitch,
                ),
                const Divider(height: 1),
              ],
              if (sess.role == 'teacher') ...[
                WorkplacesEntryTile(appState: appState),
                const Divider(height: 1),
              ],
              ListTile(
                leading: Icon(Icons.notifications_outlined, color: cs.primary),
                title: Text(s.notificationsTitle),
                subtitle: Text(
                  unread > 0 ? 'Непрочитанных: $unread' : 'Все прочитаны',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showNotificationsSheet(context, appState),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.language, color: cs.primary),
                title: Text(s.languageLabel),
                trailing: SegmentedButton<AppLocale>(
                  segments: const [
                    ButtonSegment(value: AppLocale.ru, label: Text('RU')),
                    ButtonSegment(value: AppLocale.tg, label: Text('TJ')),
                    ButtonSegment(value: AppLocale.en, label: Text('EN')),
                  ],
                  selected: {appState.locale},
                  onSelectionChanged: (sel) => appState.setLocale(sel.first),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.palette_outlined,
                            color: cs.primary, size: 22),
                        const SizedBox(width: 14),
                        Text(
                          s.themeLabel,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        segments: [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text(s.themeSystem),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text(s.themeLight),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text(s.themeDark),
                          ),
                        ],
                        selected: {appState.themeMode},
                        onSelectionChanged: (sel) =>
                            appState.setThemeMode(sel.first),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.lock_reset_outlined, color: cs.primary),
                title: Text(s.changePassword),
                subtitle: Text(
                  s.tr('Обновить пароль входа', 'Навсозии рамзи воридшавӣ'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openChangePasswordDialog(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.devices_outlined, color: cs.primary),
                title: Text(s.activeSessionsTitle),
                subtitle: Text(
                  s.tr(
                    'Устройства и завершение других сеансов',
                    'Дастгоҳҳо ва пӯшидани сеансҳо',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openSessionsSheet(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  appState.mode == DataMode.mock
                      ? Icons.science_outlined
                      : Icons.cloud_done_outlined,
                  color: cs.primary,
                ),
                title: Text(s.dataModeLabel),
                subtitle: Text(
                  appState.mode == DataMode.mock
                      ? 'Mock (локальные демо-данные)'
                      : 'API: ${appState.baseUrl}',
                ),
                trailing: IconButton(
                  tooltip: s.dataModeLabel,
                  onPressed: () => _openDataSourceDialog(context),
                  icon: const Icon(Icons.tune),
                ),
                onTap: () => _openDataSourceDialog(context),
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

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog({required this.appState});

  final AppState appState;

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _curCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;
  String? _err;

  @override
  void dispose() {
    _curCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = L10n.of(context);
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _err = s.tr(
            'Новый пароль и подтверждение не совпадают',
            'Рамзи нав ва такрор мувофиқ нестанд',
          ));
      return;
    }
    setState(() {
      _saving = true;
      _err = null;
    });
    try {
      await widget.appState.changePassword(
        currentPassword: _curCtrl.text,
        newPassword: _newCtrl.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _err = formatUserError(e, s);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return AlertDialog(
      title: Text(s.changePassword),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_err != null) ...[
            Text(
              _err!,
              style: const TextStyle(color: LiniyaColors.red700, fontSize: 12),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: _curCtrl,
            obscureText: true,
            decoration: InputDecoration(labelText: s.currentPassword),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _newCtrl,
            obscureText: true,
            decoration: InputDecoration(labelText: s.newPassword),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _confirmCtrl,
            obscureText: true,
            decoration: InputDecoration(labelText: s.confirmPassword),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(s.cancel),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(s.save),
        ),
      ],
    );
  }
}

class _ActiveSessionsSheet extends StatefulWidget {
  const _ActiveSessionsSheet({required this.appState});

  final AppState appState;

  @override
  State<_ActiveSessionsSheet> createState() => _ActiveSessionsSheetState();
}

class _ActiveSessionsSheetState extends State<_ActiveSessionsSheet> {
  List<UserDeviceSession> _sessions = const [];
  bool _loading = true;
  bool _revoking = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final list = await widget.appState.listActiveSessions();
      if (mounted) setState(() => _sessions = list);
    } catch (e) {
      if (mounted) _err = formatUserError(e, widget.appState.strings);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _revokeOthers() async {
    setState(() => _revoking = true);
    try {
      await widget.appState.revokeOtherSessions();
      await _load();
    } catch (e) {
      if (mounted) _err = formatUserError(e, widget.appState.strings);
    } finally {
      if (mounted) setState(() => _revoking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final hasOthers = _sessions.any((item) => !item.isCurrent);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: LiniyaColors.slate300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            s.activeSessionsTitle,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          if (_err != null)
            Text(
              _err!,
              style: const TextStyle(color: LiniyaColors.red700, fontSize: 13),
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            ..._sessions.map(
              (sess) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: sess.isCurrent
                      ? LiniyaColors.success100
                      : LiniyaColors.brandSubtle,
                  child: Icon(
                    sess.isCurrent ? Icons.smartphone : Icons.laptop_mac,
                    color: sess.isCurrent
                        ? LiniyaColors.success800
                        : LiniyaColors.brandDark,
                  ),
                ),
                title: Text(
                  sess.deviceName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('${sess.platform} · ${sess.locationLabel}'),
                trailing: Text(
                  sess.lastActiveLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: sess.isCurrent
                        ? LiniyaColors.success700
                        : LiniyaColors.slate500,
                  ),
                ),
              ),
            ),
          if (hasOthers) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _revoking ? null : _revokeOthers,
              style: OutlinedButton.styleFrom(
                foregroundColor: LiniyaColors.red700,
                side: const BorderSide(color: LiniyaColors.red200),
              ),
              icon: const Icon(Icons.logout),
              label: Text(s.revokeOtherSessions),
            ),
          ],
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.close),
          ),
        ],
      ),
    );
  }
}
