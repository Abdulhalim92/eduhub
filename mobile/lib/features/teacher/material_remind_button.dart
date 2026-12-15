import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';

/// Кнопка «Напомнить не открывшим» под списком «Кто открыл» (эскиз
/// `MaterialDetail`).
///
/// Серверного метода для напоминаний нет, поэтому действие демонстрационное:
/// сообщение показывается, но ничего не отправляется. Повторное нажатие
/// заблокировано, чтобы не создавать иллюзию повторной рассылки. В режиме API
/// ([available] == false) кнопка отключена с пояснением «недоступно», чтобы не
/// вводить в заблуждение.
class RemindUnopenedButton extends StatefulWidget {
  const RemindUnopenedButton({
    super.key,
    required this.count,
    this.available = true,
  });

  /// Сколько учеников ещё не открыли материал.
  final int count;

  /// Есть ли напоминания в текущем режиме данных (mock — да, API — нет).
  final bool available;

  @override
  State<RemindUnopenedButton> createState() => _RemindUnopenedButtonState();
}

class _RemindUnopenedButtonState extends State<RemindUnopenedButton> {
  bool _done = false;

  void _remind() {
    final s = L10n.of(context);
    setState(() => _done = true);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(s.matReminderSent(widget.count))));
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaButton.secondary(
            key: const Key('remind-unopened'),
            label: s.matRemindUnopened,
            icon: Icons.notifications_active_outlined,
            expanded: true,
            onPressed: (_done || !widget.available) ? null : _remind,
          ),
          if (!widget.available)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                s.matRemindUnavailable,
                key: const Key('remind-unavailable'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: context.inkSubtle),
              ),
            ),
        ],
      ),
    );
  }
}
