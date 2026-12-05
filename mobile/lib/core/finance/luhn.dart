/// Проверка номера карты по алгоритму Луна и разбор срока действия.
/// Номер карты нигде не сохраняется и не логируется.

/// Номер карты с учётом длины 13–19 цифр и контрольной суммы Луна.
bool luhnValid(String input) {
  final digits = input.replaceAll(RegExp(r'[\s-]'), '');
  if (!RegExp(r'^\d{13,19}$').hasMatch(digits)) return false;
  var sum = 0;
  var alt = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var d = digits.codeUnitAt(i) - 0x30;
    if (alt) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
    alt = !alt;
  }
  return sum % 10 == 0;
}

/// Срок «MM/YY» не истёк на момент [now] (карта действует до конца указанного месяца).
bool expiryValid(String input, DateTime now) {
  final m = RegExp(r'^(\d{2})\s*/\s*(\d{2})$').firstMatch(input.trim());
  if (m == null) return false;
  final month = int.parse(m.group(1)!);
  final year = 2000 + int.parse(m.group(2)!);
  if (month < 1 || month > 12) return false;
  final firstOfNext = DateTime(year, month + 1, 1);
  return now.isBefore(firstOfNext);
}

bool cvcValid(String input) => RegExp(r'^\d{3}$').hasMatch(input.trim());

/// Тестовые карты имитации эквайринга.
const String kTestCardSuccess = '4242 4242 4242 4242';
const String kTestCardDeclined = '4000 0000 0000 0002';
const String kTestCard3ds = '4000 0000 0000 3220';

/// Код подтверждения 3-D Secure в демонстрации.
const String kTestThreeDsCode = '123456';

/// Форматирует ввод номера карты группами по 4 цифры.
String formatCardNumber(String input) {
  final d = input.replaceAll(RegExp(r'\D'), '');
  final cut = d.length > 19 ? d.substring(0, 19) : d;
  final b = StringBuffer();
  for (var i = 0; i < cut.length; i++) {
    if (i > 0 && i % 4 == 0) b.write(' ');
    b.write(cut[i]);
  }
  return b.toString();
}
