import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import 'teacher_admin_chat.dart';

/// «Помощь»: ответы на частые вопросы и связь с администратором центра в чате.
class TeacherHelpScreen extends StatefulWidget {
  const TeacherHelpScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<TeacherHelpScreen> createState() => _TeacherHelpScreenState();
}

class _TeacherHelpScreenState extends State<TeacherHelpScreen> {
  int? _open;

  static const _icons = [
    Icons.menu_book_outlined,
    Icons.schedule_rounded,
    Icons.account_balance_wallet_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.helpTitle,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: LiniyaCard(
                      key: Key('helpItem-$i'),
                      radius: 18,
                      onTap: () =>
                          setState(() => _open = _open == i ? null : i),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              LiniyaIconBox(icon: _icons[i]),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(s.helpQuestion(i),
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: context.ink)),
                              ),
                              Icon(
                                  _open == i
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                  color: context.inkSubtle),
                            ],
                          ),
                          if (_open == i) ...[
                            const SizedBox(height: 8),
                            Text(s.helpAnswer(i),
                                key: Key('helpAnswer-$i'),
                                style: TextStyle(
                                    fontSize: 14,
                                    height: 1.4,
                                    color: context.inkSubtle)),
                          ],
                        ],
                      ),
                    ),
                  ),
                LiniyaRowCard(
                  key: const Key('helpWriteAdmin'),
                  title: s.writeToAdmin,
                  subtitle: s.helpWriteAdmin,
                  leading: const LiniyaIconBox(
                      icon: Icons.chat_bubble_outline_rounded),
                  onTap: () => openAdminChat(context, widget.appState),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
