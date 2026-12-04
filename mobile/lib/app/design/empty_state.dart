import 'package:flutter/material.dart';

import '../theme.dart';
import 'buttons.dart';

/// Тема пустого состояния: определяет монохромный значок.
enum EmptyScene { book, notebook, checklist, magnifier, wifiOff }

/// Универсальное пустое/ошибочное состояние: сцена, заголовок, подсказка и
/// необязательная кнопка действия.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.hint,
    this.scene = EmptyScene.book,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.card = true,
  });

  final String title;
  final String? hint;
  final EmptyScene scene;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;

  /// Оборачивать в карточку (в списках) или рисовать без неё (на весь экран).
  final bool card;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color:
                    dark ? LiniyaColors.darkInfoBg : LiniyaColors.brandSubtle,
                shape: BoxShape.circle,
              ),
              child: Icon(
                switch (scene) {
                  EmptyScene.book => Icons.menu_book_outlined,
                  EmptyScene.notebook => Icons.edit_note_outlined,
                  EmptyScene.checklist => Icons.checklist_rounded,
                  EmptyScene.magnifier => Icons.search_off_rounded,
                  EmptyScene.wifiOff => Icons.wifi_off_rounded,
                },
                size: 34,
                color: dark ? LiniyaColors.darkBrand : LiniyaColors.brand,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface),
          ),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: dark ? LiniyaColors.darkSubtext : LiniyaColors.slate500,
              ),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            LiniyaButton(
                label: actionLabel!, icon: actionIcon, onPressed: onAction),
          ],
        ],
      ),
    );
    return Semantics(
      container: true,
      child: card
          ? Card(child: SizedBox(width: double.infinity, child: body))
          : Center(child: body),
    );
  }
}
