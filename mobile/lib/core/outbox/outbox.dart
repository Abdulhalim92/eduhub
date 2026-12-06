import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../error/api_error.dart';
import '../net/network_error.dart';

/// Тип отложенной операции преподавателя. Только то, что безопасно повторять.
enum OutboxKind { attendance, points }

/// Отложенная запись: хранится без токена (токен берётся из текущей сессии при отправке).
class OutboxOp {
  const OutboxOp({
    required this.id,
    required this.kind,
    required this.accountId,
    required this.centerId,
    required this.payload,
    required this.createdAt,
    this.attempts = 0,
  });

  /// Он же Idempotency-Key: при повторе уходит тот же самый.
  final String id;
  final OutboxKind kind;
  final int accountId;
  final int centerId;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final int attempts;

  OutboxOp withAttempt() => OutboxOp(
        id: id,
        kind: kind,
        accountId: accountId,
        centerId: centerId,
        payload: payload,
        createdAt: createdAt,
        attempts: attempts + 1,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'accountId': accountId,
        'centerId': centerId,
        'payload': payload,
        'createdAt': createdAt.toIso8601String(),
        'attempts': attempts,
      };

  static OutboxOp? tryParse(Object? raw) {
    if (raw is! Map) return null;
    try {
      final kind = OutboxKind.values.firstWhere((k) => k.name == raw['kind']);
      return OutboxOp(
        id: raw['id'] as String,
        kind: kind,
        accountId: (raw['accountId'] as num).toInt(),
        centerId: (raw['centerId'] as num).toInt(),
        payload: Map<String, dynamic>.from(raw['payload'] as Map),
        createdAt: DateTime.parse(raw['createdAt'] as String),
        attempts: (raw['attempts'] as num? ?? 0).toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Постоянное хранилище очереди.
abstract class OutboxStore {
  Future<List<OutboxOp>> load();
  Future<void> save(List<OutboxOp> ops);
}

/// Очередь в SharedPreferences (JSON). Сбой хранилища не роняет приложение.
class PrefsOutboxStore implements OutboxStore {
  static const _key = 'liniya_outbox_json';

  @override
  Future<List<OutboxOp>> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List;
      return list.map(OutboxOp.tryParse).whereType<OutboxOp>().toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> save(List<OutboxOp> ops) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (ops.isEmpty) {
        await p.remove(_key);
      } else {
        await p.setString(_key, jsonEncode(ops.map((e) => e.toJson()).toList()));
      }
    } catch (_) {}
  }
}

class MemoryOutboxStore implements OutboxStore {
  List<OutboxOp> _ops = const [];

  @override
  Future<List<OutboxOp>> load() async => List.of(_ops);

  @override
  Future<void> save(List<OutboxOp> ops) async => _ops = List.of(ops);
}

/// Итог одного прогона отправки.
class OutboxFlushResult {
  const OutboxFlushResult({
    this.sent = 0,
    this.dropped = 0,
    this.remaining = 0,
    this.stoppedByNetwork = false,
    this.unauthorized = false,
  });

  final int sent;
  final int dropped;
  final int remaining;
  final bool stoppedByNetwork;
  final bool unauthorized;
}

/// Отправка одной операции. Бросает исключение при неудаче (ApiException или сетевая ошибка).
typedef OutboxSender = Future<void> Function(OutboxOp op);

/// Очередь записей преподавателя, ожидающих сети. Лимиты исключают бесконечный повтор:
/// не более [maxQueue] операций, не более [maxAttempts] неудачных попыток на операцию.
class Outbox extends ChangeNotifier {
  Outbox({OutboxStore? store, this.maxQueue = 50, this.maxAttempts = 8})
      : _store = store ?? PrefsOutboxStore();

  final OutboxStore _store;
  final int maxQueue;
  final int maxAttempts;

  List<OutboxOp> _ops = const [];
  bool _flushing = false;
  bool _loaded = false;

  List<OutboxOp> get ops => List.unmodifiable(_ops);
  bool get isFlushing => _flushing;

  /// Число операций, подходящих под условие (обычно — «принадлежит текущей сессии»).
  int pendingWhere(bool Function(OutboxOp op) test) => _ops.where(test).length;

  Future<void> load() async {
    _ops = await _store.load();
    _loaded = true;
    notifyListeners();
  }

  /// Добавляет операцию. Возвращает false, если очередь переполнена (ничего не теряем молча).
  Future<bool> enqueue(OutboxOp op) async {
    if (!_loaded) await load();
    if (_ops.length >= maxQueue) return false;
    _ops = [..._ops, op];
    await _store.save(_ops);
    notifyListeners();
    return true;
  }

  /// Последовательно отправляет операции, для которых [belongs] истинно (аккаунт и центр
  /// текущей сессии), сохраняя порядок.
  /// 2xx и окончательные 4xx — операция удаляется; сеть, 401, 408, 429, 5xx — остаётся
  /// (с учётом попытки); на сетевой ошибке и 401 прогон прекращается.
  Future<OutboxFlushResult> flush(
    bool Function(OutboxOp op) belongs,
    OutboxSender sender,
  ) async {
    if (_flushing) {
      return OutboxFlushResult(remaining: pendingWhere(belongs));
    }
    if (!_loaded) await load();
    _flushing = true;
    notifyListeners();
    var sent = 0;
    var dropped = 0;
    var stoppedByNetwork = false;
    var unauthorized = false;
    try {
      for (final op in List.of(_ops)) {
        if (!belongs(op)) continue;
        try {
          await sender(op);
          _remove(op.id);
          await _store.save(_ops);
          sent++;
        } catch (e) {
          if (isNetworkError(e)) {
            await _recordFailure(op, droppedCounter: () => dropped++);
            stoppedByNetwork = true;
            break;
          }
          if (e is ApiException) {
            final code = e.statusCode ?? 0;
            if (code == 401) {
              unauthorized = true;
              break;
            }
            final transient = code >= 500 || code == 408 || code == 429 || code == 0;
            if (transient) {
              await _recordFailure(op, droppedCounter: () => dropped++);
              continue;
            }
            _remove(op.id);
            dropped++;
            continue;
          }
          // Непредвиденная ошибка (например, повреждённые данные): повтор не поможет.
          _remove(op.id);
          dropped++;
        }
      }
    } finally {
      _flushing = false;
      await _store.save(_ops);
      notifyListeners();
    }
    return OutboxFlushResult(
      sent: sent,
      dropped: dropped,
      remaining: pendingWhere(belongs),
      stoppedByNetwork: stoppedByNetwork,
      unauthorized: unauthorized,
    );
  }

  void _remove(String id) {
    _ops = _ops.where((o) => o.id != id).toList();
  }

  Future<void> _recordFailure(
    OutboxOp op, {
    required void Function() droppedCounter,
  }) async {
    final next = op.withAttempt();
    if (next.attempts >= maxAttempts) {
      _remove(op.id);
      droppedCounter();
    } else {
      _ops = _ops.map((o) => o.id == op.id ? next : o).toList();
    }
  }
}
