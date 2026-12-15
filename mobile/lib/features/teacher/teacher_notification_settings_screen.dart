import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/notifications/teacher_notification_prefs.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';

IconData _topicIcon(TeacherNotifTopic t) => switch (t) {
      TeacherNotifTopic.lessonStart => Icons.schedule_rounded,
      TeacherNotifTopic.unmarkedLesson => Icons.assignment_late_outlined,
      TeacherNotifTopic.parentMessages => Icons.chat_bubble_outline_rounded,
      TeacherNotifTopic.reviewWork => Icons.task_alt_rounded,
      TeacherNotifTopic.payroll => Icons.account_balance_wallet_outlined,
      TeacherNotifTopic.invitations => Icons.mail_outline_rounded,
    };

/// «Настройки уведомлений»: переключатели по темам. Хранятся на устройстве по
/// аккаунту (серверного эндпоинта настроек пока нет); «Назад» без сохранения
/// отбрасывает правки.
class TeacherNotificationSettingsScreen extends StatefulWidget {
  const TeacherNotificationSettingsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<TeacherNotificationSettingsScreen> createState() =>
      _TeacherNotificationSettingsScreenState();
}

class _TeacherNotificationSettingsScreenState
    extends State<TeacherNotificationSettingsScreen> {
  TeacherNotificationPrefs? _prefs;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    widget.appState.loadTeacherNotificationPrefs().then((p) {
      if (mounted) setState(() => _prefs = p);
    });
  }

  Future<void> _save() async {
    final prefs = _prefs;
    if (prefs == null) return;
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() => _saving = true);
    await widget.appState.saveTeacherNotificationPrefs(prefs);
    if (!mounted) return;
    setState(() => _saving = false);
    messenger.showSnackBar(SnackBar(content: Text(s.notifSettingsSaved)));
    nav.maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final prefs = _prefs;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.notifSettingsRow,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: prefs == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    children: [
                      for (final t in TeacherNotifTopic.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: LiniyaRowCard(
                            key: Key('notifTopic-${t.key}'),
                            title: s.notifTopicTitle(t.key),
                            subtitle: s.notifTopicSub(t.key),
                            leading: LiniyaIconBox(icon: _topicIcon(t)),
                            trailing: Switch(
                              key: Key('notifSwitch-${t.key}'),
                              value: prefs.isOn(t),
                              onChanged: (v) => setState(
                                  () => _prefs = prefs.withTopic(t, v)),
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(s.notifSettingsLocalNote,
                          style: TextStyle(
                              fontSize: 12, color: context.inkSubtle)),
                    ],
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: LiniyaButton(
                key: const Key('saveNotifSettings'),
                label: s.save,
                expanded: true,
                loading: _saving,
                onPressed: prefs == null || _saving ? null : _save,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
