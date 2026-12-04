import 'package:flutter/material.dart';

import '../../core/materials/material_content_logic.dart';
import '../../l10n/app_strings.dart';

/// Поле конспекта с панелью «заголовок / список / жирный». Панель правит текст по простой
/// разметке (`# `, `- `, `**`), под ней обычное многострочное поле.
class NoteEditorField extends StatelessWidget {
  const NoteEditorField({
    super.key,
    required this.controller,
    this.errorText,
    this.onChanged,
  });

  final TextEditingController controller;
  final String? errorText;
  final VoidCallback? onChanged;

  void _apply(TextEditResult Function(String, int, int) fn) {
    final sel = controller.selection;
    final text = controller.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final r = fn(text, start, end);
    controller.value = TextEditingValue(
      text: r.text,
      selection: TextSelection(baseOffset: r.start, extentOffset: r.end),
    );
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.bodyLabel,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              key: const Key('tb-heading'),
              avatar: const Icon(Icons.title, size: 18),
              label: Text(s.toolbarHeading),
              onPressed: () => _apply(toggleHeading),
            ),
            ActionChip(
              key: const Key('tb-list'),
              avatar: const Icon(Icons.format_list_bulleted, size: 18),
              label: Text(s.toolbarList),
              onPressed: () => _apply(toggleBullet),
            ),
            ActionChip(
              key: const Key('tb-bold'),
              avatar: const Icon(Icons.format_bold, size: 18),
              label: Text(s.toolbarBold),
              onPressed: () => _apply(toggleBold),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('note-body-field'),
          controller: controller,
          minLines: 8,
          maxLines: 20,
          keyboardType: TextInputType.multiline,
          decoration: InputDecoration(
            hintText: s.bodyHintText,
            errorText: errorText,
            alignLabelWithHint: true,
          ),
        ),
      ],
    );
  }
}
