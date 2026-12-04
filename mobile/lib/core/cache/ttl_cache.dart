import 'dart:async';

/// Небольшой кеш с TTL и дедупликацией одновременных одинаковых загрузок.
///
/// Зачем: экраны «Где я работаю», «Мои группы» и «Зарплата» читают одни и те же словари
/// (филиалы, группы по центрам). Без кеша каждый вход на экран = новая пачка запросов.
/// Кеш гарантирует: одна загрузка на ключ, пока данные свежие; параллельные вызовы делят один Future;
/// ошибка не кешируется (следующий вызов пробует снова).
class TtlCache<K, V> {
  TtlCache({this.ttl = const Duration(seconds: 60), DateTime Function()? now})
      : _now = now ?? DateTime.now;

  /// Время жизни записи; [Duration.zero] — кеш выключен (остаётся только дедупликация).
  final Duration ttl;
  final DateTime Function() _now;

  final Map<K, _Entry<V>> _values = {};
  final Map<K, Future<V>> _inFlight = {};

  /// Возвращает свежее значение из кеша либо вызывает [loader] один раз на ключ.
  /// [force] пропускает кеш (pull-to-refresh), но всё равно делит уже идущую загрузку.
  Future<V> get(K key, Future<V> Function() loader, {bool force = false}) {
    if (!force) {
      final hit = _values[key];
      if (hit != null && _now().difference(hit.at) < ttl) {
        return Future<V>.value(hit.value);
      }
    }
    final running = _inFlight[key];
    if (running != null) return running;

    final future = loader();
    _inFlight[key] = future;
    future.then<void>((v) {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
        _values[key] = _Entry(v, _now());
      }
    }, onError: (Object _) {
      if (identical(_inFlight[key], future)) _inFlight.remove(key);
    });
    return future;
  }

  /// Сбрасывает один ключ (после мутации).
  void invalidate(K key) {
    _values.remove(key);
    _inFlight.remove(key);
  }

  /// Сбрасывает записи, подходящие под [test].
  void invalidateWhere(bool Function(K key) test) {
    _values.removeWhere((k, _) => test(k));
    _inFlight.removeWhere((k, _) => test(k));
  }

  void clear() {
    _values.clear();
    _inFlight.clear();
  }
}

class _Entry<V> {
  _Entry(this.value, this.at);
  final V value;
  final DateTime at;
}
