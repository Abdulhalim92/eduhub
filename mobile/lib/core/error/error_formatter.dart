import 'dart:async';

import '../../l10n/app_strings.dart';
import 'api_error.dart';

/// Преобразует любые исключения в дружелюбное сообщение для пользователя на выбранном языке.
String formatUserError(Object error, AppStrings strings) {
  if (error is ApiException) {
    if (error.isNotAvailable || error.code == 'NOT_IMPLEMENTED') {
      return strings.featureNotAvailable;
    }
    if (error.statusCode == 401) {
      return strings.tr(
        'Сессия истекла. Войдите в аккаунт снова.',
        'Мӯҳлати сессия ба охир расид. Аз нав ворид шавед.',
      );
    }
    final isServerFault =
        (error.statusCode ?? 0) >= 500 || error.code == 'INTERNAL';
    final rid = error.requestId;
    if (isServerFault && rid != null && rid.isNotEmpty) {
      return '${error.message}\n${strings.requestIdLabel}: $rid';
    }
    return error.message;
  }
  if (error is TimeoutException) {
    return strings.tr(
      'Сервер не ответил вовремя. Проверьте интернет-соединение и повторите.',
      'Сервер дар вақташ ҷавоб надод. Пайвасти интернетро санҷед.',
    );
  }
  final raw = error.toString();
  final lower = raw.toLowerCase();
  if (lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('failed host lookup') ||
      lower.contains('connection refused')) {
    return strings.tr(
      'Нет связи с сервером. Проверьте подключение к интернету.',
      'Бо сервер пайваст нест. Интернетро санҷед.',
    );
  }
  if (raw.startsWith('Exception: ')) {
    return raw.substring('Exception: '.length);
  }
  return raw;
}
