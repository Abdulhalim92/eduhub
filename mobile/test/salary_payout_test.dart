import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/outbox/outbox.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _session = MobileSession(
  accountId: 5,
  phone: '+992',
  name: 'Преп',
  tenantId: 1,
  tenantName: 'Сино',
  role: 'teacher',
  teacherId: 1,
  token: 'tok',
  refreshToken: '',
);

void main() {
  group('TeacherPayoutMethod + AppPreferences', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('round-trip JSON и isSet/needsRequisites', () {
      const m = TeacherPayoutMethod(
          channel: PayoutChannel.card, requisites: '0000111122223333');
      final back = TeacherPayoutMethod.fromJson(m.toJson());
      expect(back.channel, PayoutChannel.card);
      expect(back.requisites, '0000111122223333');
      expect(back.needsRequisites, isTrue);
      expect(const TeacherPayoutMethod().isSet, isFalse); // cashCenter без реквизитов
    });

    test('сохранение/чтение по аккаунту, изоляция', () async {
      final prefs = AppPreferences(sessionStore: MemorySessionStore());
      expect(await prefs.loadPayoutMethod(5), isNull);
      await prefs.savePayoutMethod(
          5, const TeacherPayoutMethod(channel: PayoutChannel.card, requisites: '123'));
      final loaded = await prefs.loadPayoutMethod(5);
      expect(loaded?.channel, PayoutChannel.card);
      expect(loaded?.requisites, '123');
      expect(await prefs.loadPayoutMethod(6), isNull);
    });
  });

  group('MockEduRepository: выплаты', () {
    test('история засеяна, демо-выплата добавляется и идемпотентна', () async {
      final repo = MockEduRepository();
      final seeded = await repo.listTeacherPayouts(
          centerId: 1, teacherId: 1, token: 't');
      expect(seeded.length, greaterThanOrEqualTo(2));

      final p1 = await repo.emulateTeacherPayout(
        centerId: 1,
        teacherId: 1,
        periodLabel: 'Тест 2026',
        amountDirams: 100000,
        channel: PayoutChannel.card,
        requisites: '999',
        token: 't',
      );
      final after = await repo.listTeacherPayouts(
          centerId: 1, teacherId: 1, token: 't');
      expect(after.length, seeded.length + 1);
      expect(after.first.periodLabel, 'Тест 2026'); // новые — первыми (по дате)

      // Повторная выплата за тот же период не дублируется.
      final p2 = await repo.emulateTeacherPayout(
        centerId: 1,
        teacherId: 1,
        periodLabel: 'Тест 2026',
        amountDirams: 100000,
        channel: PayoutChannel.card,
        requisites: '999',
        token: 't',
      );
      expect(p2.id, p1.id);
      final after2 = await repo.listTeacherPayouts(
          centerId: 1, teacherId: 1, token: 't');
      expect(after2.length, after.length);
    });
  });

  group('AppState: способ выплаты', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
    });

    AppState newState() => AppState(
          preferences: AppPreferences(sessionStore: MemorySessionStore()),
          outbox: Outbox(store: MemoryOutboxStore()),
        )..debugSetSession(_session);

    test('setPayoutMethod сохраняет, logout сбрасывает', () async {
      final state = newState();
      expect(state.payoutMethod.channel, PayoutChannel.cashCenter);
      await state.setPayoutMethod(const TeacherPayoutMethod(
          channel: PayoutChannel.bankTransfer, requisites: 'acc-1'));
      expect(state.payoutMethod.channel, PayoutChannel.bankTransfer);
      expect(state.payoutMethod.requisites, 'acc-1');
      state.logout();
      expect(state.payoutMethod.channel, PayoutChannel.cashCenter);
    });
  });
}
