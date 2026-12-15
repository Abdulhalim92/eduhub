import 'package:flutter/material.dart';

import '../../app/tabbed_shell.dart';
import '../../core/chat/teacher_chat_logic.dart';
import '../../data/models/teacher_chat_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'teacher_chat_thread_screen.dart';
import 'teacher_tabs.dart';

/// «Написать администратору»: открывает чат с администрацией центра, если такой
/// собеседник есть в списке контактов; иначе переключает на вкладку «Чаты».
/// Экран открывается внутри вкладки, нижнее меню остаётся видно.
Future<void> openAdminChat(BuildContext context, AppState app) async {
  final s = L10n.of(context);
  final scope = TabbedShellScope.maybeOf(context);
  TeacherChatContact? admin;
  try {
    final contacts = await app.listTeacherChatContacts();
    for (final c in contacts) {
      if (c.kind == TeacherChatKind.center) {
        admin = c;
        break;
      }
    }
  } catch (_) {
    // Контакты недоступны (режим API без чатов): откроем список чатов.
  }
  if (!context.mounted) return;
  if (admin == null) {
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    scope?.goTo(kTeacherTabChats);
    return;
  }
  final c = admin;
  await pushInTab<void>(
    context,
    (_) => TeacherChatThreadScreen(
      appState: app,
      chatId: c.chatId,
      title: c.title,
      subtitle: chatSubtitleText(
        kind: c.kind,
        subtitle: c.subtitle,
        parentsCount: c.parentsCount,
        s: s,
      ),
      kind: c.kind,
    ),
  );
}
