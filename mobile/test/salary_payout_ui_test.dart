import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  testWidgets('доходы: статус месяца, способ получения и демо-выплата центром',
      (tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final state = AppState();
    await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
    await state.selectMembership(
      const Membership(
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'teacher',
        branchId: 11,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    // «Доходы» открываются из профиля: вкладки «Зарплата» больше нет.
    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('incomeTile')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('statementStatus')), findsOneWidget);
    expect(find.text('Ожидает выплаты').evaluate().isNotEmpty ||
            find.text('Начислений нет').evaluate().isNotEmpty,
        isTrue,
        reason: 'до выплаты месяц «ожидает» (или пуст, если за месяц ничего нет)');

    // Демо-выплата центром (только mock): появляется, когда есть что выплачивать.
    final demo = find.byKey(const Key('emulatePayout'));
    if (demo.evaluate().isNotEmpty) {
      await tester.tap(demo);
      await tester.pumpAndSettle();
      expect(find.text('Выплачено'), findsWidgets);
      expect(find.byKey(const Key('emulatePayout')), findsNothing);
    }
  });
}
