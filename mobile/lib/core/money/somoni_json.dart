/// Граница API: бэкенд передаёт деньги числом сомони с двумя знаками
/// (`297.50`, `900`), внутри приложения — целые дирамы.

const int kDiramPerSomoni = 100;

final _somoniText = RegExp(r'^(-?)(\d+)(?:\.(\d{1,2}))?$');

/// Сомони из JSON → дирамы.
///
/// - `num`: `(v * 100).round()`; для значений с не более чем двумя знаками
///   в пределах NUMERIC(14,2) результат точен, округление гасит ошибку double.
/// - `String` («52.50»): разбор текстом без double; больше двух знаков или
///   не число — `FormatException` (как и раньше, мусор не маскируется нулём).
/// - `null` → 0. Прочие типы — `FormatException`.
int somoniToDirams(Object? somoni) {
  if (somoni == null) return 0;
  if (somoni is num) return (somoni * kDiramPerSomoni).round();
  if (somoni is String) {
    final m = _somoniText.firstMatch(somoni.trim().replaceAll(',', '.'));
    if (m == null) {
      throw const FormatException('Некорректная денежная сумма');
    }
    final dirams = int.parse(m.group(2)!) * kDiramPerSomoni +
        int.parse((m.group(3) ?? '').padRight(2, '0'));
    return m.group(1) == '-' ? -dirams : dirams;
  }
  throw const FormatException('Некорректная денежная сумма');
}

/// Дирамы → число сомони для тела запроса.
///
/// Целые сомони уходят как `int` (`900`), остальное как `dirams / 100`:
/// double с двумя знаками сериализуется кратчайшим представлением (`297.5`,
/// `0.01`), которое сервер читает точно.
num diramsToSomoniJson(int dirams) => dirams % kDiramPerSomoni == 0
    ? dirams ~/ kDiramPerSomoni
    : dirams / kDiramPerSomoni;
