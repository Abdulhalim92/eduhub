import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/chat/teacher_chat_logic.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/teacher_chat_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'teacher_chat_thread_screen.dart';
import 'teacher_header_parts.dart';
import 'teacher_new_chat_screen.dart';
import 'teacher_search_field.dart';

/// Вкладка «Чаты»: список переписок преподавателя (родители, группы, центр).
///
/// Список с фильтрами (все, родители, группы, центр), поиском, счётчиками
/// непрочитанных и кнопкой «Новое сообщение»; нажатие открывает переписку.
/// Данные идут через `EduRepository.listTeacherChats` (mock; в API-режиме сервер
/// пока не отдаёт чаты, и экран показывает ошибку «функция в разработке» с
/// кнопкой повтора).
class TeacherChatsScreen extends StatefulWidget {
  const TeacherChatsScreen({
    super.key,
    required this.appState,
    this.shell,
    this.onUnreadChanged,
  });

  final AppState appState;
  final TabbedShellController? shell;

  /// Сообщает суммарное число непрочитанных для бейджа вкладки.
  final ValueChanged<int>? onUnreadChanged;

  @override
  State<TeacherChatsScreen> createState() => _TeacherChatsScreenState();
}

class _TeacherChatsScreenState extends State<TeacherChatsScreen> {
  List<TeacherChatPreview>? _chats;
  Object? _error;
  bool _loading = true;
  int _requestSeq = 0;
  TeacherChatKind? _kind;
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.appState.teacherChatsRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.appState.teacherChatsRevision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.appState.listTeacherChats();
      if (!mounted || seq != _requestSeq) return;
      setState(() => _chats = list);
      widget.onUnreadChanged?.call(totalUnread(list));
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _error = e);
      widget.onUnreadChanged?.call(0);
    } finally {
      if (mounted && seq == _requestSeq) setState(() => _loading = false);
    }
  }

  /// Открывает переписку внутри вкладки; после возврата список перечитывается
  /// (новое сообщение, сброшенные непрочитанные, бейдж вкладки).
  Future<void> _open(TeacherChatPreview chat) async {
    final s = L10n.of(context);
    // Сразу гасим счётчик: переписка отметит чат прочитанным при открытии.
    final reset = resetUnread(_chats ?? const [], chat.id);
    setState(() => _chats = reset);
    widget.onUnreadChanged?.call(totalUnread(reset));
    await pushInTab<void>(
      context,
      (_) => TeacherChatThreadScreen(
        appState: widget.appState,
        chatId: chat.id,
        title: chat.title,
        subtitle: chatSubtitleText(
          kind: chat.kind,
          subtitle: chat.subtitle,
          parentsCount: chat.parentsCount,
          s: s,
        ),
        kind: chat.kind,
      ),
    );
    if (mounted) _load();
  }

  Future<void> _newMessage() async {
    await pushInTab<void>(
      context,
      (_) => TeacherNewChatScreen(appState: widget.appState),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiniyaMintHeader(
          title: s.tabChats,
          subtitleWidget: TeacherCenterSubtitle(appState: widget.appState),
          actions: [
            TeacherHeaderActions(
                appState: widget.appState, shell: widget.shell),
          ],
          extra: TeacherSearchField(
            key: const Key('chatsSearch'),
            hint: s.chatsSearchHint,
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: _body(context, s)),
              Positioned(
                right: 16,
                bottom: 16,
                child: _NewMessageButton(
                  label: s.chatsNewMessage,
                  onPressed: _newMessage,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context, AppStrings s) {
    if (_loading && _chats == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _chats == null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            key: const Key('chatsError'),
            card: false,
            scene: EmptyScene.wifiOff,
            title: formatUserError(_error!, s),
            actionLabel: s.retry,
            onAction: _load,
          ),
        ),
      );
    }
    final all = _chats ?? const <TeacherChatPreview>[];
    final shown = filterChats(all, kind: _kind, query: _query);
    final now = DateTime.now();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
        children: [
          LiniyaPillChipRow(chips: [
            for (final f in [
              (null, s.chatFilterAll),
              (TeacherChatKind.parent, s.chatFilterParents),
              (TeacherChatKind.group, s.chatFilterGroups),
              (TeacherChatKind.center, s.chatFilterCenter),
            ])
              LiniyaPillChip(
                key: Key('chatFilter-${f.$1?.name ?? 'all'}'),
                label: f.$2,
                selected: _kind == f.$1,
                onTap: () => setState(() => _kind = f.$1),
              ),
          ]),
          const SizedBox(height: 14),
          if (shown.isEmpty)
            EmptyState(
              key: const Key('chatsEmpty'),
              scene: all.isEmpty ? EmptyScene.book : EmptyScene.magnifier,
              title: all.isEmpty ? s.chatsEmpty : s.chatsNothingFound,
              hint: all.isEmpty ? s.chatsEmptyHint : null,
            )
          else
            PaginatedSection<TeacherChatPreview>(
              items: shown,
              resetKey: '${_kind?.name}|$_query',
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, chat, _) => _ChatRow(
                chat: chat,
                timeLabel: chatTimeLabel(chat.lastAt, now, s),
                onTap: () => _open(chat),
              ),
            ),
        ],
      ),
    );
  }
}

/// Кнопка «Новое сообщение» (58×58, скругление 20) в правом нижнем углу списка.
class _NewMessageButton extends StatelessWidget {
  const _NewMessageButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: context.accent,
          elevation: 4,
          shadowColor: context.accent.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('newChatButton'),
            onTap: onPressed,
            child: SizedBox(
              width: 58,
              height: 58,
              child: Icon(
                Icons.edit_outlined,
                size: 24,
                color: Theme.of(context).colorScheme.onPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({
    required this.chat,
    required this.timeLabel,
    required this.onTap,
  });

  final TeacherChatPreview chat;
  final String timeLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final subtitle = chat.kind == TeacherChatKind.group
        ? s.groupChatSub(chat.parentsCount ?? 0)
        : chat.subtitle;
    return LiniyaCard(
      key: Key('chat-${chat.id}'),
      onTap: onTap,
      radius: LiniyaRadii.cardLarge,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          if (chat.kind == TeacherChatKind.group)
            const LiniyaIconBox(icon: Icons.groups_rounded, size: 46)
          else
            LiniyaAvatar(name: chat.title, size: 46),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        chat.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: context.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      timeLabel,
                      style: TextStyle(fontSize: 12, color: context.inkSubtle),
                    ),
                  ],
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.successFg,
                  ),
                ),
                Text(
                  chatLastLine(chat, s),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: context.inkSubtle),
                ),
              ],
            ),
          ),
          if (chat.unread > 0) ...[
            const SizedBox(width: 8),
            Container(
              constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.accent,
                borderRadius: BorderRadius.circular(LiniyaRadii.pill),
              ),
              child: Text(
                '${chat.unread}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onPrimary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
