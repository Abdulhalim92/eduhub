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

  testWidgets('родитель не видит материалы и список сдачи ДЗ (req родитель #6)',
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
        tenantId: 2,
        tenantName: 'Умед Плюс',
        role: 'parent',
        branchId: 21,
      ),
    );
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    // Прокручиваем весь список ребёнка, чтобы построились все секции.
    for (var i = 0; i < 6; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await tester.pump();
    }

    // Разделы с содержимым материалов и списком сдачи заданий убраны.
    expect(find.text('Материалы курса'), findsNothing);
    expect(find.text('ДЗ на сдачу'), findsNothing);
  });
}
