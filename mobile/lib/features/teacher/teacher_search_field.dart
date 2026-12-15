import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Поле поиска в мятной шапке (эскиз): белая «таблетка» с лупой, без рамки.
class TeacherSearchField extends StatelessWidget {
  const TeacherSearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.controller,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder none() => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        );
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 14, color: context.inkSubtle),
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: none(),
        enabledBorder: none(),
        focusedBorder: none(),
      ),
    );
  }
}
