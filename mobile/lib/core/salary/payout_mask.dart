/// Маска реквизитов выплаты. Полный номер карты или счёта не хранится и не
/// показывается: остаются только последние четыре цифры (Q-044, money.md).
library;

const String _bullets = '••';

/// Только цифры строки.
String digitsOf(String raw) => raw.replaceAll(RegExp(r'\D'), '');

/// «•• 4417» по любой записи с не менее чем четырьмя цифрами; иначе пустая строка.
/// Уже замаскированная запись («•••• 4821») остаётся маской с теми же четырьмя цифрами.
String maskRequisites(String raw) {
  final d = digitsOf(raw);
  if (d.length < 4) return '';
  return '$_bullets ${d.substring(d.length - 4)}';
}

/// Поле ввода показывает номер в привычном виде, но без открытых цифр,
/// кроме последних четырёх: «•••• •••• •••• 4417».
String maskedCardField(String raw) {
  final d = digitsOf(raw);
  if (d.length < 4) return '';
  return '•••• •••• •••• ${d.substring(d.length - 4)}';
}

/// Допустимый ввод нового номера: для карты не менее 12 цифр, для счёта не менее 6.
bool isValidNewRequisites(String raw, {required bool card}) =>
    digitsOf(raw).length >= (card ? 12 : 6);

/// Это значение — ровно то, что показало поле с маской (пользователь ничего не менял).
bool isUnchangedMask(String input, String original) {
  final o = original.trim();
  return o.isNotEmpty && input.trim() == o;
}
