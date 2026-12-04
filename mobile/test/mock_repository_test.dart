import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';

void main() {
  late MockEduRepository repo;

  setUp(() {
    repo = MockEduRepository();
  });

  test('SYS-ACC-030 / BR-025: блокировка OTP после 5 неверных попыток',
      () async {
    for (var i = 0; i < 4; i++) {
      await expectLater(
        () => repo.verifyOtp(MockEduRepository.demoPhone, '0000'),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'UNAUTHENTICATED')),
      );
    }
    await expectLater(
      () => repo.verifyOtp(MockEduRepository.demoPhone, '0000'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'LOCKED')),
    );
  });

  test('BR-035: вход по OTP возвращает список ролей и открывает сессию teacher',
      () async {
    final res = await repo.verifyOtp(
      MockEduRepository.demoPhone,
      MockEduRepository.demoOtp,
    );
    expect(res.selectToken, isNotNull);
    expect(res.memberships.length, greaterThan(1));

    final session = await repo.selectMembership(
      selectToken: res.selectToken!,
      tenantId: 1,
      role: 'teacher',
    );
    expect(session.role, 'teacher');
    expect(session.tenantName, 'Сино Академия');
  });

  test('LRN-TCH-010: гео-чек-ин проверяет радиус 100 м от филиала', () async {
    final branches = await repo.listBranches(1, token: 't');
    final b = branches.first;

    await expectLater(
      () => repo.startShift(
        centerId: 1,
        teacherId: 1,
        branch: b.name,
        lat: b.lat + 0.004,
        lng: b.lng,
        token: 't',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'CONFLICT')),
    );

    final shift = await repo.startShift(
      centerId: 1,
      teacherId: 1,
      branch: b.name,
      lat: b.lat + 0.0002,
      lng: b.lng,
      token: 't',
    );
    expect(shift.isActive, isTrue);
    expect(shift.geoChecked, isTrue);
  });

  test('LRN-TCH-040 / BR-011: причина < 5 символов и превышение бюджета отклоняются',
      () async {
    await expectLater(
      () => repo.grantPoints(
        centerId: 1,
        groupId: 10,
        studentId: 101,
        amount: 20,
        reason: 'ок',
        token: 't',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    await expectLater(
      () => repo.grantPoints(
        centerId: 1,
        groupId: 10,
        studentId: 101,
        amount: 9999,
        reason: 'Отличное решение задачи',
        token: 't',
      ),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );

    final remaining = await repo.grantPoints(
      centerId: 1,
      groupId: 10,
      studentId: 101,
      amount: 30,
      reason: 'Активность на уроке',
      token: 't',
    );
    expect(remaining, 350);
  });

  test('LRN-TCH-020 / CTR-PAY-010: проведение урока начисляет зарплату',
      () async {
    final before = await repo.listSalaryAccruals(
      centerId: 1,
      teacherId: 1,
      token: 't',
    );
    final detail = await repo.getLesson(centerId: 1, lessonId: 200, token: 't');
    await repo.setAttendance(
      centerId: 1,
      lessonId: 200,
      entries: detail.students
          .map((s) => s.copyWith(status: AttendanceStatus.present))
          .toList(),
      token: 't',
    );
    final conducted = await repo.conductLesson(
      centerId: 1,
      lessonId: 200,
      token: 't',
    );
    expect(conducted.isConducted, isTrue);

    final after = await repo.listSalaryAccruals(
      centerId: 1,
      teacherId: 1,
      token: 't',
    );
    expect(after.length, before.length + 1);
    expect(after.first.amountDirams, 10000); // 5 учеников × 20 сомони
  });
}
