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

  testWidgets('зарплата: раздел «Выплаты» со способом и историей',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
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

    await tester.tap(find.text('Зарплата'));
    await tester.pumpAndSettle();

    final payouts = find.text('Выплаты');
    await tester.scrollUntilVisible(payouts, 200,
        scrollable: find.byType(Scrollable).first);
    expect(payouts, findsOneWidget);
    expect(find.text('Куда начисляют'), findsOneWidget);
    // История выплат перенесена в отдельный экран «История выплат».
    expect(find.text('Выплат пока не было.'), findsNothing);
    expect(find.text('Имитировать выплату центром'), findsWidgets);
  });
}
