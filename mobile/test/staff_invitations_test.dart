import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Приглашения в штат (CTR-STF-010, SYS-ACC-040, BR-041): вход из профиля и с экрана
// выбора роли, принятие добавляет членство, отклонение требует подтверждения.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  /// Высокий экран: список приглашений ленивый, раздел «Обработанные» ниже сгиба.
  void tallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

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

  Future<void> openProfileInvitations(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.person_outline).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('invitationsTile')));
    await tester.pumpAndSettle();
  }

  testWidgets('профиль: строка с бейджем числа приглашений открывает список', (tester) async {
    tallScreen(tester);
    final state = await teacherState();
    final n = state.pendingStaffInvitationsCount;
    expect(n, greaterThan(0));

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.person_outline).last);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('invitationsBadge')), findsOneWidget);
    expect(find.text('$n'), findsWidgets, reason: 'бейдж с числом приглашений');
    await tester.tap(find.byKey(const Key('invitationsTile')));
    await tester.pumpAndSettle();

    expect(find.text('Приглашения в сотрудники'), findsOneWidget);
    expect(find.byKey(const Key('invitation-501')), findsOneWidget);
    expect(find.text('Лицей Инновация'), findsWidgets);
  });

  testWidgets('принять приглашение: появляется членство и центр, карточка уходит в «Обработанные»',
      (tester) async {
    tallScreen(tester);
    final state = await teacherState();
    final before = state.pendingStaffInvitationsCount;
    expect(state.centersForRole('teacher').any((c) => c.tenantId == 4), isFalse);

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    await openProfileInvitations(tester);

    await tester.tap(find.byKey(const Key('accept-501')));
    await tester.pumpAndSettle();

    expect(state.pendingStaffInvitationsCount, before - 1);
    expect(state.centersForRole('teacher').any((c) => c.tenantId == 4), isTrue,
        reason: 'после принятия центр «Лицей Инновация» среди центров преподавателя');
    expect(find.text('Вы добавлены в «Лицей Инновация»'), findsOneWidget);
    expect(find.text('Обработанные'), findsOneWidget);
    expect(find.text('Принято'), findsWidgets);
    expect(find.byKey(const Key('accept-501')), findsNothing);
  });

  testWidgets('отклонить приглашение: сначала подтверждение, отмена ничего не меняет',
      (tester) async {
    tallScreen(tester);
    final state = await teacherState();
    final before = state.pendingStaffInvitationsCount;

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    await openProfileInvitations(tester);

    await tester.tap(find.byKey(const Key('decline-502')));
    await tester.pumpAndSettle();
    expect(find.text('Отклонить приглашение?'), findsOneWidget);

    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(state.pendingStaffInvitationsCount, before, reason: 'отмена не отклоняет');

    await tester.tap(find.byKey(const Key('decline-502')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmDecline')));
    await tester.pumpAndSettle();

    expect(state.pendingStaffInvitationsCount, before - 1);
    expect(find.text('Отклонено'), findsWidgets);
    expect(state.centersForRole('center_admin').any((c) => c.tenantId == 3), isFalse,
        reason: 'отказ не создаёт членство');
  });

  testWidgets('экран выбора роли показывает приглашения, в том числе без активных ролей',
      (tester) async {
    final state = await teacherState();
    final n = state.pendingStaffInvitationsCount;

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    state.beginMembershipSwitch();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('invitationBanner')), findsOneWidget);
    expect(find.text(state.strings.newStaffInvitationBanner(n)), findsOneWidget);

    await tester.tap(find.byKey(const Key('invitationBanner')));
    await tester.pumpAndSettle();
    expect(find.text('Приглашения в сотрудники'), findsOneWidget);
  });

  testWidgets('разные статусы: активные сверху, обработанные ниже с метками', (tester) async {
    tallScreen(tester);
    final state = await teacherState();

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    await openProfileInvitations(tester);

    // Ожидают ответа: 501–506 (срок не вышел). Просроченные в счётчик не входят.
    expect(state.pendingStaffInvitationsCount, 6);
    for (final id in [501, 502, 503, 504, 505, 506]) {
      expect(find.byKey(Key('accept-$id')), findsOneWidget, reason: 'приглашение $id активно');
    }
    expect(find.text('Истекает сегодня'), findsOneWidget, reason: '504: осталось 5 часов');

    // Обработанные: принято (500, 511), отклонено (510), отозвано (509), истекло (507, 508).
    expect(find.text('Принято'), findsNWidgets(2));
    expect(find.text('Отклонено'), findsOneWidget);
    expect(find.text('Отозвано центром'), findsOneWidget);
    expect(find.text('Срок истёк'), findsNWidgets(2));
    for (final id in [500, 507, 508, 509, 510, 511]) {
      expect(find.byKey(Key('invitation-$id')), findsOneWidget);
      expect(find.byKey(Key('accept-$id')), findsNothing,
          reason: 'на $id ответить нельзя');
      expect(find.byKey(Key('decline-$id')), findsNothing);
    }
  });

  testWidgets('принять приглашение на другую роль в центре: роль добавляется', (tester) async {
    tallScreen(tester);
    final state = await teacherState();
    expect(state.centersForRole('cashier').any((c) => c.tenantId == 4), isFalse);

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    await openProfileInvitations(tester);
    await tester.tap(find.byKey(const Key('accept-504')));
    await tester.pumpAndSettle();

    expect(state.centersForRole('cashier').any((c) => c.tenantId == 4), isTrue);
    expect(state.pendingStaffInvitationsCount, 5);
    expect(find.text('Вы добавлены в «Лицей Инновация»'), findsOneWidget);
  });

  group('правила сервера в моке (BR-041)', () {
    late MockEduRepository repo;
    setUp(() => repo = MockEduRepository());

    Future<void> expectConflict(int id, {required bool accept}) async {
      await expectLater(
        () => repo.respondStaffInvitation(
            invitationId: id, accept: accept, token: 't'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'CONFLICT')),
      );
    }

    test('просроченное нельзя ни принять, ни отклонить', () async {
      await expectConflict(507, accept: true);
      await expectConflict(508, accept: false);
    });

    test('отозванное центром нельзя принять', () async {
      await expectConflict(509, accept: true);
    });

    test('просроченное и отозванное не создают членство', () async {
      final before = (await repo.loadMyMemberships(token: 't', locale: 'ru')).length;
      for (final id in [507, 509]) {
        try {
          await repo.respondStaffInvitation(
              invitationId: id, accept: true, token: 't');
        } on ApiException catch (_) {}
      }
      final after = (await repo.loadMyMemberships(token: 't', locale: 'ru')).length;
      expect(after, before);
    });

    test('повторный ответ на обработанное идемпотентен', () async {
      final again = await repo.respondStaffInvitation(
          invitationId: 511, accept: true, token: 't');
      expect(again.isAccepted, isTrue);
      final declinedAgain = await repo.respondStaffInvitation(
          invitationId: 510, accept: true, token: 't');
      expect(declinedAgain.isDeclined, isTrue,
          reason: 'отклонённое не превращается в принятое повторным ответом');
    });

    test('статусы в списке: ожидают, истекли, отозвано, принято, отклонено', () async {
      final list = await repo.listStaffInvitations(token: 't');
      final now = DateTime.now();
      expect(list.where((i) => i.isActionableAt(now)).length, 6);
      expect(list.where((i) => i.isExpiredAt(now)).map((i) => i.id).toSet(), {507, 508});
      expect(list.where((i) => i.isRevoked).map((i) => i.id), [509]);
      expect(list.where((i) => i.isAccepted).map((i) => i.id).toSet(), {500, 511});
      expect(list.where((i) => i.isDeclined).map((i) => i.id), [510]);
    });
  });
}
