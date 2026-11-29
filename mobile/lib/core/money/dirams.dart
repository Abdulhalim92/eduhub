/// Денежная единица платформы — целые дирамы (1 сомони = 100 дирам, BR-027).
/// Внутри расчётов и DTO используется только int, без float.
class Dirams {
  const Dirams._();

  /// Форматирует сумму в дирамах в строку вида "120 с." или "120,50 с.".
  static String format(int dirams, {String currencyLabel = 'с.'}) {
    final negative = dirams < 0;
    final absVal = dirams.abs();
    final somoni = absVal ~/ 100;
    final rem = absVal % 100;
    final somoniStr = _formatThousands(somoni);
    final sign = negative ? '-' : '';
    if (rem == 0) {
      return '$sign$somoniStr $currencyLabel';
    }
    final remStr = rem.toString().padLeft(2, '0');
    return '$sign$somoniStr,$remStr $currencyLabel';
  }

  static String _formatThousands(int value) {
    final s = value.toString();
    if (s.length <= 3) return s;
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buf.write(' ');
      }
      buf.write(s[i]);
    }
    return buf.toString();
  }
}
