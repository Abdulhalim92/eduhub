import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Вариант в нижнем листе одиночного выбора.
class IncomeChoiceOption<T> {
  const IncomeChoiceOption(this.value, this.label,
      {this.sub, required this.key});
  final T value;
  final String label;
  final String? sub;
  final String key;
}

/// Выбор значения; `null` вместо него — лист закрыт без выбора (само значение
/// может быть `null`, например «Все группы»).
class IncomeChoicePicked<T> {
  const IncomeChoicePicked(this.value);
  final T value;
}

/// Нижний лист одиночного выбора для фильтров вкладки «Доходы» и истории выплат.
Future<IncomeChoicePicked<T>?> showIncomeChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<IncomeChoiceOption<T>> options,
  required T selected,
  required bool Function(T a, T b) equals,
  String? emptyHint,
}) {
  return showModalBottomSheet<IncomeChoicePicked<T>>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(title,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: ctx.ink)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final o in options)
                    ListTile(
                      key: Key(o.key),
                      title: Text(o.label),
                      subtitle: o.sub == null ? null : Text(o.sub!),
                      trailing: equals(o.value, selected)
                          ? Icon(Icons.check_rounded, color: ctx.accent)
                          : null,
                      selected: equals(o.value, selected),
                      onTap: () =>
                          Navigator.of(ctx).pop(IncomeChoicePicked<T>(o.value)),
                    ),
                  if (emptyHint != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                      child: Text(emptyHint,
                          style: TextStyle(fontSize: 13, color: ctx.inkSubtle)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Чип в [IncomeChipsRow]: с [weight] он сжимается (подпись обрезается
/// многоточием) пропорционально весу, без [weight] держит свою ширину.
class IncomeChipSlot {
  const IncomeChipSlot(this.child, {this.weight});

  final Widget child;
  final int? weight;
}

/// Строка чипов, которая всегда помещается в ширину экрана без прокрутки:
/// чипы с весом делят остаток и сокращают подписи многоточием.
class IncomeChipsRow extends StatelessWidget {
  const IncomeChipsRow({super.key, required this.slots});

  final List<IncomeChipSlot> slots;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < slots.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          slots[i].weight == null
              ? slots[i].child
              : Flexible(flex: slots[i].weight!, child: slots[i].child),
        ],
      ],
    );
  }
}
