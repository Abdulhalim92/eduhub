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

  testWidgets('журнал: отметки доступны только после «Начать урок»',
      (tester) async {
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

    final openJournal = find.textContaining('Ближайший урок:');
    await tester.ensureVisible(openJournal);
    await tester.pumpAndSettle();
    await tester.tap(openJournal);
    await tester.pumpAndSettle();

    // До начала: кнопка «Начать урок» видна, «Все были» недоступна.
    expect(find.byKey(const Key('startLesson')), findsOneWidget);
    final markAll = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Все были'),
    );
    expect(markAll.onPressed, isNull);

    // Начинаем урок — окно открывается. Живой таймер каждую секунду просит
    // новый кадр, поэтому pumpAndSettle здесь не завершится: качаем кадры вручную.
    await tester.tap(find.byKey(const Key('startLesson')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('startLesson')), findsNothing);
    final markAllAfter = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Все были'),
    );
    expect(markAllAfter.onPressed, isNotNull);
  });

  testWidgets(
      'LRN-TCH-010: «Начать урок» → таймер → «Закончить урок» → урок проведён',
      (tester) async {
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

    final openJournal = find.textContaining('Ближайший урок:');
    await tester.ensureVisible(openJournal);
    await tester.pumpAndSettle();
    await tester.tap(openJournal);
    await tester.pumpAndSettle();

    // До старта: есть «Начать урок», таймера и «Закончить урок» нет.
    expect(find.byKey(const Key('startLesson')), findsOneWidget);
    expect(find.byKey(const Key('lessonTimerPanel')), findsNothing);
    expect(find.byKey(const Key('finishLesson')), findsNothing);

    await tester.tap(find.byKey(const Key('startLesson')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Урок идёт: таймер «прошло / план» и кнопка «Закончить урок».
    expect(find.byKey(const Key('lessonTimerPanel')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('lessonTimerText'))).data,
      contains(' / '),
    );
    expect(find.byKey(const Key('finishLesson')), findsOneWidget);

    // Завершение: сводка в диалоге, затем занятие «Проведён» и таймер исчезает.
    await tester.tap(find.byKey(const Key('finishLesson')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('Присутствуют:'), findsOneWidget);

    await tester.tap(find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(ElevatedButton, 'Закончить урок'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('lessonTimerPanel')), findsNothing);
    expect(find.byKey(const Key('finishLesson')), findsNothing);
    expect(find.textContaining('Урок проведён'), findsWidgets);
  });
}
