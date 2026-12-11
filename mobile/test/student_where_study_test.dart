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

  testWidgets('ученик видит «Где я учусь»: центр и группа', (tester) async {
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
        tenantId: 3,
        tenantName: 'Ориён Лингва',
        role: 'student',
        branchId: 31,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();

    final heading = find.text('Где я учусь');
    await tester.scrollUntilVisible(heading, 200,
        scrollable: find.byType(Scrollable).first);
    expect(heading, findsOneWidget);
    // Название центра показано в карточке.
    expect(find.text('Ориён Лингва'), findsWidgets);
  });
}
