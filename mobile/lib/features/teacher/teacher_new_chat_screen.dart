import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/chat/teacher_chat_logic.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/teacher_chat_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'teacher_chat_thread_screen.dart';
import 'teacher_search_field.dart';

/// «Новое сообщение» (эскиз NewChat): поиск, группы, администрация центра и
/// родители учеников преподавателя. Телефонов нет: общение идёт внутри
/// приложения. Выбор собеседника открывает переписку вместо этого экрана, и
/// «Назад» из неё возвращает в список чатов.
class TeacherNewChatScreen extends StatefulWidget {
  const TeacherNewChatScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<TeacherNewChatScreen> createState() => _TeacherNewChatScreenState();
}

class _TeacherNewChatScreenState extends State<TeacherNewChatScreen> {
  List<TeacherChatContact>? _contacts;
  Object? _error;
  String _query = '';
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ticket = ++_request;
    setState(() => _error = null);
    try {
      final list = await widget.appState.listTeacherChatContacts();
      if (!mounted || ticket != _request) return;
      setState(() => _contacts = list);
    } catch (e) {
      if (!mounted || ticket != _request) return;
      setState(() => _error = e);
    }
  }

  void _open(TeacherChatContact c) {
    final s = L10n.of(context);
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => TeacherChatThreadScreen(
          appState: widget.appState,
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.chatsNewMessage,
            onBack: () => Navigator.of(context).maybePop(),
            extra: TeacherSearchField(
              key: const Key('newChatSearch'),
              hint: s.chatsSearchHint,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(child: _body(context, s)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AppStrings s) {
    final contacts = _contacts;
    if (contacts == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (contacts == null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            key: const Key('newChatError'),
            card: false,
            scene: EmptyScene.wifiOff,
            title: formatUserError(_error!, s),
            actionLabel: s.retry,
            onAction: _load,
          ),
        ),
      );
    }
    final shown = filterContacts(contacts, _query);
    List<TeacherChatContact> of(TeacherChatKind k) => [
          for (final c in shown)
            if (c.kind == k) c
        ];
    final groups = of(TeacherChatKind.group);
    final center = of(TeacherChatKind.center);
    final parents = of(TeacherChatKind.parent);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
      children: [
        if (shown.isEmpty)
          EmptyState(
            key: const Key('newChatEmpty'),
            scene: EmptyScene.magnifier,
            title: s.newChatNothing,
          ),
        if (groups.isNotEmpty) ...[
          _Heading(s.newChatGroupsTitle),
          PaginatedSection<TeacherChatContact>(
            items: groups,
            resetKey: 'g|$_query',
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, c, _) =>
                _ContactRow(contact: c, onTap: _open),
          ),
          const SizedBox(height: 16),
        ],
        if (center.isNotEmpty) ...[
          _Heading(s.newChatCenterTitle),
          for (final c in center) _ContactRow(contact: c, onTap: _open),
          const SizedBox(height: 16),
        ],
        if (parents.isNotEmpty) ...[
          _Heading(s.newChatParentsTitle),
          PaginatedSection<TeacherChatContact>(
            items: parents,
            resetKey: 'p|$_query',
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, c, _) =>
                _ContactRow(contact: c, onTap: _open),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          s.newChatPrivacy,
          key: const Key('newChatPrivacy'),
          style: TextStyle(fontSize: 12, height: 1.4, color: context.inkSubtle),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: context.ink,
          ),
        ),
      );
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact, required this.onTap});

  final TeacherChatContact contact;
  final ValueChanged<TeacherChatContact> onTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final c = contact;
    final isGroup = c.kind == TeacherChatKind.group;
    return Padding(
      padding:
          EdgeInsets.only(bottom: c.kind == TeacherChatKind.center ? 8 : 0),
      child: LiniyaRowCard(
        key: Key('contact-${c.chatId}'),
        title: c.title,
        subtitle: chatSubtitleText(
          kind: c.kind,
          subtitle: c.subtitle,
          parentsCount: c.parentsCount,
          s: s,
        ),
        leading: isGroup
            ? CourseCover(subject: c.title, size: 44, radius: 14)
            : LiniyaAvatar(name: c.title, size: 44),
        onTap: () => onTap(c),
      ),
    );
  }
}
