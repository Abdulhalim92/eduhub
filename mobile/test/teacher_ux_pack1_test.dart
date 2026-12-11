import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/state/app_state.dart';

// Пакет 1 UX-правок кабинета препода. Логика переключения роли/центра
// (#12 возврат из переключения, #1 фильтр только teacher). Навигация карточек
// «Сегодня» (#5) и отсутствие перекрытия нижним меню (#6) — вёрстка/навигация,
// проверяются ручным запуском: тесты вёрстку не воспроизводят.
void main() {
  const session = MobileSession(
    accountId: 1,
    phone: '+992 90 555 01 01',
    name: 'Карим Назаров',
    tenantId: 1,
    tenantName: 'Сино Академия',
    role: 'teacher',
    token: 't',
    refreshToken: 'r',
    memberships: [
      Membership(
          tenantId: 1, tenantName: 'Сино Академия', role: 'teacher', branchId: 11),
      Membership(
          tenantId: 2, tenantName: 'Умед Плюс', role: 'teacher', branchId: 21),
      Membership(
          tenantId: 3, tenantName: 'Ориён Лингва', role: 'parent', branchId: 31),
    ],
  );

  test('#12 отмена переключения возвращает прежнюю сессию', () {
    final state = AppState()..debugSetSession(session);
    expect(state.session, isNotNull);

    state.beginMembershipSwitch(roleFilter: 'teacher');
    expect(state.session, isNull, reason: 'во время выбора сессии нет');
    expect(state.isSwitchingMembership, isTrue);

    state.cancelMembershipSwitch();
    expect(identical(state.session, session), isTrue,
        reason: 'восстановлена та же сессия, без повторного входа');
    expect(state.isSwitchingMembership, isFalse);
  });

  test('#1 в переключении препода показаны только teacher-членства', () {
    final state = AppState()..debugSetSession(session);

    state.beginMembershipSwitch(roleFilter: 'teacher');
    final shown = state.pendingMemberships;

    expect(shown.length, 2);
    expect(shown.every((m) => m.role == 'teacher'), isTrue);
  });

  test('без фильтра показаны все членства', () {
    final state = AppState()..debugSetSession(session);

    state.beginMembershipSwitch();
    expect(state.pendingMemberships.length, 3);
  });
}
