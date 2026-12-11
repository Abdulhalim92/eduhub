import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/design/design.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/salary_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> teacher() async {
  final state = AppState(initialRepository: MockEduRepository());
  await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
  await state.selectMembership(const Membership(
      tenantId: 1, tenantName: 'Сино Академия', role: 'teacher', branchId: 11));
  return state;
}

Widget host(AppState s) => MaterialApp(
      builder: (context, nav) => L10n(strings: s.strings, child: nav!),
      home: Scaffold(body: SalaryScreen(appState: s)),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  // Постраничный список начислений живёт на экране «Начисления за уроки»
  // (покрыт pagination_test.dart), на вкладке «Зарплата» его больше нет.
  testWidgets('зарплата: на вкладке нет списка начислений и пагинатора',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = await teacher();
    await tester.pumpWidget(host(state));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(find.text('Прошлый месяц'),
        find.byType(ListView).first, const Offset(0, 400));
    await tester.tap(find.text('Прошлый месяц'));
    await tester.pumpAndSettle();

    expect(find.byType(Paginator), findsNothing);
    expect(find.byKey(const Key('paginatorCaption')), findsNothing);
    expect(find.text('Начислений за период нет'), findsNothing);
  });
}
