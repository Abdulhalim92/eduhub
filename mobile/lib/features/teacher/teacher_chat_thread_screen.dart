import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/chat/teacher_chat_logic.dart';
import '../../core/error/error_formatter.dart';
import '../../core/net/network_error.dart';
import '../../data/models/teacher_chat_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';

/// Переписка преподавателя (эскиз Thread): пузыри (свои — цвета бренда, чужие —
/// белые), разделитель дня, время, быстрые ответы над полем ввода и отправка.
///
/// При открытии чат отмечается прочитанным. Повторная отправка того же текста
/// после сбоя идёт с прежним ключом идемпотентности и не создаёт дубль. Тексты
/// сообщений нигде не логируются. В API-режиме методы репозитория бросают
/// `notAvailable`, и экран показывает состояние «недоступно» с повтором.
class TeacherChatThreadScreen extends StatefulWidget {
  const TeacherChatThreadScreen({
    super.key,
    required this.appState,
    required this.chatId,
    required this.title,
    required this.subtitle,
    required this.kind,
  });

  final AppState appState;
  final int chatId;
  final String title;

  /// Уже готовая подпись («мама Нигины · Web Frontend» или «Чат группы · 8 родителей»).
  final String subtitle;
  final TeacherChatKind kind;

  @override
  State<TeacherChatThreadScreen> createState() =>
      _TeacherChatThreadScreenState();
}

class _TeacherChatThreadScreenState extends State<TeacherChatThreadScreen> {
  final _input = TextEditingController();
  List<TeacherChatMessage>? _messages;
  Object? _error;
  Object? _sendError;
  bool _sending = false;
  int _request = 0;

  /// Ключ идемпотентности текущей попытки: живёт, пока текст не изменился.
  String? _pendingKey;
  String? _pendingText;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ticket = ++_request;
    setState(() => _error = null);
    try {
      final list = await widget.appState.listTeacherChatMessages(widget.chatId);
      if (!mounted || ticket != _request) return;
      setState(() => _messages = list);
      // Открытие переписки = прочитано; сбой отметки не мешает читать.
      try {
        await widget.appState.markTeacherChatRead(widget.chatId);
      } catch (_) {}
    } catch (e) {
      if (!mounted || ticket != _request) return;
      setState(() => _error = e);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (_sending || !canSendChatText(text)) return;
    if (_pendingText != text) {
      _pendingKey = generateUuid();
      _pendingText = text;
    }
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      final msg = await widget.appState.sendTeacherChatMessage(
        widget.chatId,
        text,
        idempotencyKey: _pendingKey!,
      );
      if (!mounted) return;
      setState(() {
        _messages = mergeMessage(_messages ?? const [], msg);
        _pendingKey = null;
        _pendingText = null;
      });
      _input.clear();
    } catch (e) {
      if (mounted) setState(() => _sendError = e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: widget.title,
            subtitle: widget.subtitle.isEmpty ? null : widget.subtitle,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: _body(context, s)),
          if (_messages != null) _composer(context, s),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AppStrings s) {
    final messages = _messages;
    if (messages == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (messages == null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            key: const Key('threadError'),
            card: false,
            scene: EmptyScene.wifiOff,
            title: formatUserError(_error!, s),
            actionLabel: s.retry,
            onAction: _load,
          ),
        ),
      );
    }
    if (messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            s.chatThreadEmpty,
            key: const Key('threadEmpty'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: context.inkSubtle),
          ),
        ),
      );
    }
    final items = buildThreadItems(messages);
    final now = DateTime.now();
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[items.length - 1 - i];
        return switch (item) {
          ChatDayItem(:final day) => _DaySeparator(
              label: chatDayLabel(day, now, s),
              day: day,
            ),
          ChatBubbleItem(:final message) => _Bubble(message: message),
        };
      },
    );
  }

  Widget _composer(BuildContext context, AppStrings s) {
    final surface = Theme.of(context).colorScheme.surface;
    final canSend = canSendChatText(_input.text) && !_sending;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: surface,
        border: Border(top: BorderSide(color: context.hairline)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: LiniyaPillChipRow(chips: [
              for (var i = 0; i < s.chatQuickReplies.length; i++)
                LiniyaPillChip(
                  key: Key('quickReply-$i'),
                  label: s.chatQuickReplies[i],
                  onTap: () {
                    _input.text = s.chatQuickReplies[i];
                    _input.selection =
                        TextSelection.collapsed(offset: _input.text.length);
                  },
                ),
            ]),
          ),
          if (_sendError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text(
                '${s.chatSendFailed}: ${formatUserError(_sendError!, s)}',
                key: const Key('chatSendError'),
                style: TextStyle(fontSize: 12, color: context.dangerFg),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('chatInput'),
                    controller: _input,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 2000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: s.chatInputHint,
                      counterText: '',
                      filled: true,
                      fillColor: context.altSurface,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Semantics(
                  button: true,
                  label: s.chatSendAction,
                  excludeSemantics: true,
                  child: Material(
                    color: canSend
                        ? context.accent
                        : context.accent.withValues(alpha: 0.4),
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const Key('chatSendButton'),
                      onTap: canSend ? _send : null,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: _sending
                            ? Padding(
                                padding: const EdgeInsets.all(14),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color:
                                      Theme.of(context).colorScheme.onPrimary,
                                ),
                              )
                            : Icon(
                                Icons.send_rounded,
                                size: 22,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.label, required this.day});

  final String label;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          key: Key('chatDay-${day.year}-${day.month}-${day.day}'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: context.successBg,
            borderRadius: BorderRadius.circular(LiniyaRadii.pill),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: context.successFg,
            ),
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final TeacherChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromMe;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    final bg = mine ? context.accent : Theme.of(context).colorScheme.surface;
    final fg = mine ? onPrimary : context.ink;
    final meta = mine ? onPrimary.withValues(alpha: 0.8) : context.inkSubtle;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        key: Key('bubble-${message.id}'),
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(mine ? 20 : 6),
            bottomRight: Radius.circular(mine ? 6 : 20),
          ),
          boxShadow: mine || context.isDark
              ? null
              : const [
                  BoxShadow(
                    color: LiniyaColors.shadowSoft,
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                message.text,
                style: TextStyle(fontSize: 15, height: 1.35, color: fg),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              chatMessageTime(message.sentAt),
              style: TextStyle(
                fontSize: 11,
                color: meta,
                fontFeatures: LiniyaType.tabular,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
