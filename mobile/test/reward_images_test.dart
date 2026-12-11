import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Витрина наград показывает картинки по категориям (Noto Emoji, Apache 2.0).
/// Проверяем, что файлы на месте и это валидные PNG; привязка путей — в student_shell.
void main() {
  const paths = [
    'assets/images/reward_merch.png',
    'assets/images/reward_discount.png',
    'assets/images/reward_privilege.png',
  ];

  test('картинки наград существуют и являются PNG', () {
    for (final path in paths) {
      final file = File(path);
      expect(file.existsSync(), isTrue, reason: 'нет файла $path');
      final bytes = file.readAsBytesSync();
      expect(bytes.length, greaterThan(500), reason: 'слишком маленький $path');
      // Сигнатура PNG: 0x89 'P' 'N' 'G'.
      expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47],
          reason: 'не PNG: $path');
    }
  });

  test('картинки зарегистрированы в LICENSES.md', () {
    final licenses = File('assets/images/LICENSES.md').readAsStringSync();
    for (final path in paths) {
      final name = path.split('/').last;
      expect(licenses.contains(name), isTrue,
          reason: '$name не описан в LICENSES.md');
    }
  });
}
