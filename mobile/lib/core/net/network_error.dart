import 'dart:async';
import 'dart:math';

import 'package:http/http.dart' as http;

/// Ошибка транспорта: запрос не получил ответа сервера (нет сети, DNS, обрыв, таймаут).
/// Бизнес-ошибки сервера (ApiException) сюда не относятся.
bool isNetworkError(Object error) {
  if (error is TimeoutException || error is http.ClientException) return true;
  final name = error.runtimeType.toString();
  return name == 'SocketException' ||
      name == 'HandshakeException' ||
      name == 'TlsException';
}

final Random _secure = Random.secure();

/// Случайный идентификатор формата UUID v4 для заголовков Idempotency-Key / X-Request-Id.
String generateUuid() {
  final bytes = List<int>.generate(16, (_) => _secure.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int from, int to) => bytes
      .sublist(from, to)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}
