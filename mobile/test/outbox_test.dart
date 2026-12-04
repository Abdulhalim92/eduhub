import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/outbox/outbox.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Репозиторий с управляемыми сбоями записи; остальное — демо-данные mock.
class _FlakyRepo extends MockEduRepository {
  Object? failure;
  final attendanceKeys = <String?>[];
  final pointKeys = <String?>[];

  @override
  Future<LessonDetail> setAttendance({
    required int centerId,
    required int lessonId,
    required List<AttendanceEntry> entries,
    required String token,
    String? idempotencyKey,
  }) async {
    attendanceKeys.add(idempotencyKey);
    if (failure != null) throw failure!;
    return LessonDetail.fromJson({
      'lesson': {
        'id': lessonId,
        'groupId': 1,
        'date': '2026-12-01',
        'status': 'planned',
      },
      'students': entries.map((e) => e.toJson()).toList(),
    });
  }

  @override
  Future<int> grantPoints({
    required int centerId,
    required int groupId,
    required int studentId,
    required int amount,
    required String reason,
    int? lessonId,
    required String token,
    String? idempotencyKey,
  }) async {
    pointKeys.add(idempotencyKey);
    if (failure != null) throw failure!;
    return 90;
  }
}

const _entries = [
  AttendanceEntry(studentId: 1, name: 'A', status: AttendanceStatus.present),
];

const _session = MobileSession(
  accountId: 7,
  phone: '+992',
  name: 'T',
  tenantId: 3,
  tenantName: 'C',
  role: 'teacher',
  token: 'tok',
  refreshToken: '',
);

AppState _api(_FlakyRepo repo, Outbox outbox) {
  final state = AppState(
    initialRepository: repo,
    initialMode: DataMode.api,
    preferences: AppPreferences(sessionStore: MemorySessionStore()),
    outbox: outbox,
  );
  state.debugSetSession(_session);
  return state;
}

ApiException _api4xx(int code) =>
    ApiException(code: 'VALIDATION', message: 'bad', statusCode: code);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('сетевая ошибка ставит отметки в очередь с Idempotency-Key', () async {
    final repo = _FlakyRepo()..failure = http.ClientException('offline');
    final outbox = Outbox(store: MemoryOutboxStore());
    final state = _api(repo, outbox);

    final res = await state.saveAttendance(10, _entries);

    expect(res.queued, isTrue);
    expect(res.detail, isNull);
    expect(state.pendingOutboxCount, 1);
    expect(outbox.ops.single.id, repo.attendanceKeys.single);
    expect(outbox.ops.single.kind, OutboxKind.attendance);
  });

  test('таймаут тоже ставит отметки в очередь', () async {
    final repo = _FlakyRepo()..failure = TimeoutException('slow');
    final state = _api(repo, Outbox(store: MemoryOutboxStore()));
    expect((await state.saveAttendance(10, _entries)).queued, isTrue);
  });

  test('бизнес-ошибка 4xx не попадает в очередь и пробрасывается', () async {
    final repo = _FlakyRepo()..failure = _api4xx(400);
    final outbox = Outbox(store: MemoryOutboxStore());
    final state = _api(repo, outbox);

    await expectLater(
      state.saveAttendance(10, _entries),
      throwsA(isA<ApiException>()),
    );
    expect(state.pendingOutboxCount, 0);
    await expectLater(
      state.grantPoints(groupId: 1, studentId: 1, amount: 5, reason: 'hello'),
      throwsA(isA<ApiException>()),
    );
    expect(outbox.ops, isEmpty);
  });

  test('баллы: обрыв связи в очередь, таймаут (доставка неизвестна) — нет', () async {
    final repo = _FlakyRepo()..failure = http.ClientException('offline');
    final outbox = Outbox(store: MemoryOutboxStore());
    final state = _api(repo, outbox);

    final queued = await state.grantPoints(
        groupId: 1, studentId: 1, amount: 5, reason: 'hello');
    expect(queued.queued, isTrue);
    expect(outbox.ops.single.kind, OutboxKind.points);

    repo.failure = TimeoutException('slow');
    await expectLater(
      state.grantPoints(groupId: 1, studentId: 2, amount: 5, reason: 'hello'),
      throwsA(isA<TimeoutException>()),
    );
    expect(outbox.ops.length, 1);
  });

  test('flush повторяет с тем же ключом и очищает очередь после 2xx', () async {
    final repo = _FlakyRepo()..failure = http.ClientException('offline');
    final outbox = Outbox(store: MemoryOutboxStore());
    final state = _api(repo, outbox);
    await state.saveAttendance(10, _entries);
    await state.grantPoints(groupId: 1, studentId: 1, amount: 5, reason: 'hello');
    final attendanceKey = repo.attendanceKeys.single;
    final pointsKey = repo.pointKeys.single;

    repo.failure = null;
    final result = await state.flushOutbox();

    expect(result!.sent, 2);
    expect(result.remaining, 0);
    expect(repo.attendanceKeys, [attendanceKey, attendanceKey]);
    expect(repo.pointKeys, [pointsKey, pointsKey]);
    expect(state.pendingOutboxCount, 0);
  });

  test('окончательный 4xx при повторе удаляет операцию', () async {
    final repo = _FlakyRepo()..failure = http.ClientException('offline');
    final outbox = Outbox(store: MemoryOutboxStore());
    final state = _api(repo, outbox);
    await state.saveAttendance(10, _entries);

    repo.failure = _api4xx(409);
    final result = await state.flushOutbox();

    expect(result!.dropped, 1);
    expect(outbox.ops, isEmpty);
  });

  test('сеть при повторе: операция остаётся, прогон прекращается; 401 не удаляет',
      () async {
    final repo = _FlakyRepo()..failure = http.ClientException('offline');
    final outbox = Outbox(store: MemoryOutboxStore());
    final state = _api(repo, outbox);
    await state.saveAttendance(10, _entries);

    final r1 = await state.flushOutbox();
    expect(r1!.stoppedByNetwork, isTrue);
    expect(outbox.ops.single.attempts, 1);

    repo.failure = const ApiException(
        code: 'UNAUTHORIZED', message: 'x', statusCode: 401);
    final r2 = await state.flushOutbox();
    expect(r2!.unauthorized, isTrue);
    expect(outbox.ops.single.attempts, 1);
  });

  test('лимиты: размер очереди и число попыток', () async {
    final outbox = Outbox(store: MemoryOutboxStore(), maxQueue: 2, maxAttempts: 2);
    OutboxOp op(String id) => OutboxOp(
          id: id,
          kind: OutboxKind.attendance,
          accountId: 7,
          centerId: 3,
          payload: const {},
          createdAt: DateTime(2026),
        );
    expect(await outbox.enqueue(op('a')), isTrue);
    expect(await outbox.enqueue(op('b')), isTrue);
    expect(await outbox.enqueue(op('c')), isFalse);

    Future<void> failing(OutboxOp _) async => throw http.ClientException('x');
    // Сетевая ошибка прерывает прогон на первой операции, поэтому каждая операция
    // исчерпывает попытки за свои два прогона.
    await outbox.flush((_) => true, failing);
    expect(outbox.ops.length, 2);
    await outbox.flush((_) => true, failing);
    expect(outbox.ops.length, 1, reason: 'после maxAttempts операция отбрасывается');
    await outbox.flush((_) => true, failing);
    await outbox.flush((_) => true, failing);
    expect(outbox.ops, isEmpty);
  });

  test('чужой аккаунт или центр не отправляются под текущим токеном', () async {
    final repo = _FlakyRepo();
    final outbox = Outbox(store: MemoryOutboxStore());
    await outbox.enqueue(OutboxOp(
      id: 'other',
      kind: OutboxKind.attendance,
      accountId: 99,
      centerId: 3,
      payload: const {'lessonId': 1, 'entries': []},
      createdAt: DateTime(2026),
    ));
    final state = _api(repo, outbox);
    final result = await state.flushOutbox();
    expect(result!.sent, 0);
    expect(repo.attendanceKeys, isEmpty);
    expect(outbox.ops.length, 1);
  });

  test('PrefsOutboxStore переживает перезапуск', () async {
    final store = PrefsOutboxStore();
    final first = Outbox(store: store);
    await first.enqueue(OutboxOp(
      id: 'k1',
      kind: OutboxKind.points,
      accountId: 1,
      centerId: 2,
      payload: const {'amount': 5},
      createdAt: DateTime(2026, 1, 1),
    ));
    final second = Outbox(store: PrefsOutboxStore());
    await second.load();
    expect(second.ops.single.id, 'k1');
    expect(second.ops.single.payload['amount'], 5);
  });
}
