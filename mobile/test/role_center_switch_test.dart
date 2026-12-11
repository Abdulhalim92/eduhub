import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Роли и центры преподавателя: роль показана один раз, центр выбирается отдельно,
// системная «Назад» возвращает в кабинет, центр переключается из шапки.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  Future<AppState> teacherState() async {
    final state = AppState();
    await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
    await state.selectMembership(const Membership(
      tenantId: 1,
      tenantName: 'Сино Академия',
      role: 'teacher',
      branchId: 11,
    ));
    return state;
  }

  testWidgets('«Сменить роль»: «Преподаватель» один раз, центры считаются',
      (tester) async {
    final state = await teacherState();
    final centers = state.centersForRole('teacher');
    expect(centers.length, greaterThan(1), reason: 'в демо у преподавателя несколько центров');

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    state.beginMembershipSwitch();
    await tester.pumpAndSettle();

    expect(find.text('Преподаватель'), findsOneWidget,
        reason: 'роль не дублируется по числу центров');
    final n = centers.length;
    final label = state.strings.roleCentersCount(n);
    expect(find.text(label), findsOneWidget);
  });

  testWidgets('выбор роли с несколькими центрами спрашивает центр', (tester) async {
    final state = await teacherState();
    final centers = state.centersForRole('teacher');
    final other = centers.firstWhere((c) => c.tenantId != 1);

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    state.beginMembershipSwitch(roleFilter: 'teacher');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Преподаватель'));
    await tester.pumpAndSettle();
    expect(find.text('Выберите учебный центр'), findsOneWidget);
    expect(find.byType(ListTile), findsWidgets);

    await tester.tap(find.byKey(Key('center-${other.tenantId}')));
    await tester.pumpAndSettle();

    expect(state.session, isNotNull);
    expect(state.session!.tenantId, other.tenantId);
    expect(state.session!.role, 'teacher');
  });

  testWidgets('системная «Назад» при смене роли возвращает в кабинет', (tester) async {
    final state = await teacherState();
    final before = state.session!;

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    state.beginMembershipSwitch();
    await tester.pumpAndSettle();
    expect(state.session, isNull);
    expect(state.isSwitchingMembership, isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(state.isSwitchingMembership, isFalse);
    expect(identical(state.session, before), isTrue,
        reason: 'возврат в ту же сессию, без повторного входа');
  });

  testWidgets('шапка: переключатель центра виден, меняет центр', (tester) async {
    final state = await teacherState();
    final other =
        state.centersForRole('teacher').firstWhere((c) => c.tenantId != 1);

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    final switcher = find.byKey(const Key('centerSwitcher'));
    expect(switcher, findsOneWidget);
    await tester.tap(switcher);
    await tester.pumpAndSettle();
    expect(find.text('Выберите учебный центр'), findsOneWidget);
    // Текущий центр помечен, остальные доступны.
    expect(find.text('Текущий центр'), findsOneWidget);

    await tester.tap(find.byKey(Key('switch-center-${other.tenantId}')));
    await tester.pumpAndSettle();

    expect(state.session!.tenantId, other.tenantId);
    expect(find.textContaining(other.tenantName), findsWidgets);
  });
}
