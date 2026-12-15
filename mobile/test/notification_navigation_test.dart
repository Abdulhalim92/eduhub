import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/role_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/shared/notification_router.dart';
import 'package:liniya_mobile/features/shared/staff_invitations_screen.dart';
import 'package:liniya_mobile/features/teacher/groups_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_income_screen.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Уведомления (SYS-NTF-010): тап ведёт на целевой экран, при необходимости меняет центр,
// сообщает о недоступной цели, всегда помечает прочитанным.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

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

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.notifications_outlined).first);
    await tester.pumpAndSettle();
  }

  Future<void> tapNotification(WidgetTester tester, AppNotification n) async {
    final f = find.text(n.title);
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  AppNotification pick(AppState s, String kind, {int? centerId}) =>
      s.notifications.firstWhere((n) =>
          n.targetKind == kind && (centerId == null || n.centerId == centerId));

  testWidgets('приглашение: тап открывает экран приглашений и помечает прочитанным',
      (tester) async {
    tallScreen(tester);
    final state = await teacherState();
    final n = pick(state, 'invitation');
    expect(n.read, isFalse);

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    await openSheet(tester);
    await tapNotification(tester, n);

    expect(find.byType(StaffInvitationsScreen), findsOneWidget);
    expect(find.byType(DraggableScrollableSheet), findsNothing, reason: 'шторка закрыта');
    expect(state.notifications.firstWhere((x) => x.id == n.id).read, isTrue);
    expect(state.session!.tenantId, 1,
        reason: 'приглашение из чужого центра не переключает центр');
  });

  testWidgets('зарплата: тап открывает «Доходы» (ведомость) в профиле', (tester) async {
    tallScreen(tester);
    final state = await teacherState();
    final n = pick(state, 'salary', centerId: 1);

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    expect(find.byType(SalaryIncomeScreen), findsNothing, reason: 'до тапа открыта вкладка «Сегодня»');
    await openSheet(tester);
    await tapNotification(tester, n);

    expect(find.byType(SalaryIncomeScreen), findsOneWidget);
  });

  testWidgets('группа: тап открывает карточку группы', (tester) async {
    tallScreen(tester);
    final state = await teacherState();
    final n = state.notifications.firstWhere((x) =>
        x.targetKind == 'group' &&
        x.centerId == 1 &&
        state.groups.any((g) => g.id == x.targetId));

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    await openSheet(tester);
    await tapNotification(tester, n);

    expect(find.byType(GroupDetailScreen), findsOneWidget);
    expect(state.notifications.firstWhere((x) => x.id == n.id).read, isTrue);
  });

  testWidgets('уведомление другого центра: центр переключается, затем переход',
      (tester) async {
    tallScreen(tester);
    final state = await teacherState();
    final n = state.notifications.firstWhere(
        (x) => x.targetKind == 'group' && x.centerId == 2);
    expect(state.session!.tenantId, 1);

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    await openSheet(tester);
    await tapNotification(tester, n);

    expect(state.session!.tenantId, 2, reason: 'центр сменился по центру уведомления');
  });

  group('маршрутизатор: граничные случаи', () {
    Future<void> run(WidgetTester tester, AppState state, AppNotification n) async {
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      final ctx = tester.element(find.byType(Scaffold).first);
      await openNotificationTarget(
        app: state,
        notification: n,
        navigator: Navigator.of(ctx, rootNavigator: true),
        messenger: ScaffoldMessenger.of(ctx),
        strings: state.strings,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('центр без роли преподавателя: сообщение, центр не меняется',
        (tester) async {
      final state = await teacherState();
      await run(
        tester,
        state,
        AppNotification(
          id: 900,
          title: 'x',
          body: 'x',
          kind: 'lesson',
          createdAt: DateTime.now(),
          targetKind: 'group',
          targetId: 10,
          centerId: 99,
        ),
      );
      expect(find.text(state.strings.notificationNoCenterAccess), findsOneWidget);
      expect(state.session!.tenantId, 1);
    });

    testWidgets('группы нет: сообщение вместо пустого экрана', (tester) async {
      final state = await teacherState();
      await run(
        tester,
        state,
        AppNotification(
          id: 901,
          title: 'x',
          body: 'x',
          kind: 'points',
          createdAt: DateTime.now(),
          targetKind: 'group',
          targetId: 9999,
          centerId: 1,
        ),
      );
      expect(find.text(state.strings.notificationTargetGone), findsOneWidget);
      expect(find.byType(GroupDetailScreen), findsNothing);
    });

    testWidgets('без цели: только отметка прочитанным, навигации нет', (tester) async {
      final state = await teacherState();
      final plain = AppNotification(
        id: 902,
        title: 'x',
        body: 'x',
        kind: 'announcement',
        createdAt: DateTime.now(),
      );
      await run(tester, state, plain);
      expect(find.byType(GroupDetailScreen), findsNothing);
      expect(find.byType(StaffInvitationsScreen), findsNothing);
    });
  });
}
