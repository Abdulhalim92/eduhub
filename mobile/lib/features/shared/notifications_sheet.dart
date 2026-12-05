import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Открывает модальный Центр уведомлений для текущей роли.
Future<void> showNotificationsSheet(
  BuildContext context,
  AppState appState,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _NotificationsSheet(appState: appState),
  );
}

class _NotificationsSheet extends StatefulWidget {
  const _NotificationsSheet({required this.appState});

  final AppState appState;

  @override
  State<_NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<_NotificationsSheet> {
  bool _onlyUnread = false;

  IconData _iconForKind(String kind) {
    switch (kind) {
      case 'salary':
      case 'payment':
        return Icons.payments_outlined;
      case 'shift':
        return Icons.location_on_outlined;
      case 'points':
        return Icons.stars_outlined;
      case 'test':
        return Icons.quiz_outlined;
      case 'nps':
        return Icons.star_outline_rounded;
      case 'lead':
        return Icons.event_note_outlined;
      case 'grade':
        return Icons.grade_outlined;
      case 'announcement':
        return Icons.campaign_outlined;
      default:
        return Icons.event_available_outlined;
    }
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes.clamp(1, 59)} мин. назад';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours} ч. назад';
    }
    return '${diff.inDays} дн. назад';
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final allItems = widget.appState.notifications;
        final items = _onlyUnread
            ? allItems.where((n) => !n.read).toList()
            : allItems;

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.64,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (_, controller) => Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: LiniyaColors.slate300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.notificationsTitle,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    if (widget.appState.unreadNotificationsCount > 0)
                      TextButton(
                        onPressed: widget.appState.markAllNotificationsRead,
                        child: Text(s.markAllRead),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                child: Row(
                  children: [
                    FilterChip(
                      label: Text('${s.all} (${allItems.length})'),
                      selected: !_onlyUnread,
                      onSelected: (_) => setState(() => _onlyUnread = false),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: Text(
                        '${s.unreadOnly} (${widget.appState.unreadNotificationsCount})',
                      ),
                      selected: _onlyUnread,
                      onSelected: (_) => setState(() => _onlyUnread = true),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text(
                          _onlyUnread
                              ? 'Непрочитанных уведомлений нет'
                              : 'Новых уведомлений пока нет',
                          style: TextStyle(
                            color: isDark
                                ? LiniyaColors.darkSubtext
                                : LiniyaColors.slate500,
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: controller,
                        padding: const EdgeInsets.all(14),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final AppNotification n = items[i];
                          final unreadBg = isDark
                              ? LiniyaColors.success800.withValues(alpha: 0.35)
                              : LiniyaColors.success50;
                          final readBg = isDark
                              ? LiniyaColors.darkCanvas
                              : LiniyaColors.slate50;

                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: n.read
                                ? null
                                : () =>
                                    widget.appState.markNotificationRead(n.id),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: n.read ? readBg : unreadBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: n.read
                                      ? (isDark
                                          ? LiniyaColors.darkBorder
                                          : LiniyaColors.slate200)
                                      : LiniyaColors.success600
                                          .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    radius: 18,
                                    backgroundColor: n.read
                                        ? (isDark
                                            ? LiniyaColors.darkBorder
                                            : LiniyaColors.slate200)
                                        : LiniyaColors.success600,
                                    child: Icon(
                                      _iconForKind(n.kind),
                                      size: 18,
                                      color: n.read
                                          ? cs.onSurface
                                          : Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                n.title,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 14,
                                                  color: cs.onSurface,
                                                ),
                                              ),
                                            ),
                                            if (!n.read)
                                              Container(
                                                width: 8,
                                                height: 8,
                                                decoration: const BoxDecoration(
                                                  color:
                                                      LiniyaColors.success600,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          n.body,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: isDark
                                                ? LiniyaColors.darkText
                                                : LiniyaColors.slate700,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _timeAgo(n.createdAt),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isDark
                                                ? LiniyaColors.darkSubtext
                                                : LiniyaColors.slate500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
