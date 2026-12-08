import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/widgets.dart';
import 'package:liniya_mobile/core/outbox/outbox.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/role_models.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _hw = HomeworkItem(
  id: 1,
  groupId: 1,
  lessonId: 1,
  subject: 'Python',
  groupName: 'A1',
  topic: 'Циклы',
  description: 'Решить 5 задач',
  dueLabel: 'до пт',
  studentId: 101,
  studentName: 'Ученик',
  status: 'assigned',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  testWidgets('диалог сдачи ДЗ: ответ-текст и реальные вложения (файл/фото)',
      (tester) async {
    final state = AppState(
      preferences: AppPreferences(sessionStore: MemorySessionStore()),
      outbox: Outbox(store: MemoryOutboxStore()),
    )..debugSetSession(const MobileSession(
        accountId: 1,
        phone: '+992',
        name: 'Ученик',
        tenantId: 1,
        tenantName: 'Центр',
        role: 'student',
        studentId: 101,
        token: 'tok',
        refreshToken: '',
      ));

    await tester.pumpWidget(MaterialApp(
      builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showSubmitHomeworkDialog(ctx, state, _hw),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget); // поле ответа
    expect(find.byKey(const Key('hwAttachFile')), findsOneWidget);
    expect(find.byKey(const Key('hwAttachPhoto')), findsOneWidget);
    // Старых фейковых пресетов больше нет.
    expect(find.text('Решение_задач.pdf'), findsNothing);
  });
}
