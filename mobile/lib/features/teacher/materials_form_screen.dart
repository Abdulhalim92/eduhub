import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import 'materials_edu_style.dart';

/// Каркас форм раздела «Материалы» по эскизу: мятная шапка с кнопкой «назад»,
/// прокручиваемое тело и нижняя панель с главным действием.
///
/// Экран открывается через `pushInTab`, поэтому нижнее меню остаётся видно, а
/// панель действия ложится над ним. Поля формы остаются у вызывающего кода:
/// каркас только раскладывает их.
class MaterialsFormScreen extends StatefulWidget {
  const MaterialsFormScreen({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    this.actions = const [],
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 20),
  });

  final String title;
  final String? subtitle;

  /// Содержимое тела, выводится списком.
  final List<Widget> children;

  /// Кнопки нижней панели (одна на всю ширину или две рядом); пусто — без панели.
  final List<Widget> actions;
  final EdgeInsets padding;

  @override
  State<MaterialsFormScreen> createState() => _MaterialsFormScreenState();
}

class _MaterialsFormScreenState extends State<MaterialsFormScreen> {
  @override
  void initState() {
    super.initState();
    // Подсказка прежнего экрана не должна закрывать нижнюю панель действия.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
    });
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title;
    final subtitle = widget.subtitle;
    final padding = widget.padding;
    final children = widget.children;
    final actions = widget.actions;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: title,
            subtitle: subtitle,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
          if (actions.isNotEmpty) LiniyaActionBar(children: actions),
        ],
      ),
    );
  }
}

/// Подпись над полем формы («Название», «Описание»…).
class MaterialsFieldLabel extends StatelessWidget {
  const MaterialsFieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 2),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: context.inkSubtle,
        ),
      ),
    );
  }
}

/// Информационная плашка (пояснение, предупреждение) на формах раздела.
class MaterialsNote extends StatelessWidget {
  const MaterialsNote({
    super.key,
    required this.text,
    this.icon = Icons.info_outline,
    this.warning = false,
  });

  final String text;
  final IconData icon;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final bg = warning ? context.warningBg : context.infoBg;
    final fg = warning ? context.warningFg : context.infoFg;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: warning ? FontWeight.w600 : FontWeight.w500,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Строка выбора с радио-индикатором (группа, центр) в карточке с зелёной рамкой.
class MaterialsChoiceTile extends StatelessWidget {
  const MaterialsChoiceTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.leading,
    this.disabled = false,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? leading;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: disabled ? 0.58 : 1,
        child: Material(
          color: disabled
              ? context.altSurface
              : selected
                  ? context.infoBg.withValues(alpha: 0.65)
                  : cs.surface,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: disabled ? null : onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected ? cs.primary : EduStyle.cardBorder(context),
                  width: selected ? 1.4 : 1,
                ),
              ),
              child: Row(
                children: [
                  leading ??
                      Icon(
                        selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        size: 22,
                        color: selected ? cs.primary : context.inkSubtle,
                      ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.inkSubtle,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected) Icon(Icons.check, size: 20, color: cs.primary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
