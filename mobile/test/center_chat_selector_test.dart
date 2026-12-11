import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/widgets.dart';
import 'package:liniya_mobile/core/outbox/outbox.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  testWidgets('чат родителя: выбор ребёнка/центра виден при нескольких детях',
      (tester) async {
    final state = AppState(
      preferences: AppPreferences(sessionStore: MemorySessionStore()),
      outbox: Outbox(store: MemoryOutboxStore()),
    )..debugSetSession(const MobileSession(
        accountId: 1,
        phone: '+992',
        name: 'Родитель',
        tenantId: 2,
        tenantName: 'Умед Плюс',
        role: 'parent',
        token: 'tok',
        refreshToken: '',
      ));

    await tester.pumpWidget(MaterialApp(
      builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showCenterChatSheet(
                ctx,
                state,
                childName: 'Амина',
                children: const ['Амина', 'Рустам'],
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Селектор ребёнка/центра показан.
    expect(find.byKey(const Key('chatChildSelector')), findsOneWidget);
    // Можно переключить на другого ребёнка (другой центр).
    await tester.tap(find.byKey(const Key('chatChildSelector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Рустам').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chatChildSelector')), findsOneWidget);
  });

  testWidgets('чат администратора: селектор не показывается', (tester) async {
    final state = AppState(
      preferences: AppPreferences(sessionStore: MemorySessionStore()),
      outbox: Outbox(store: MemoryOutboxStore()),
    )..debugSetSession(const MobileSession(
        accountId: 2,
        phone: '+992',
        name: 'Админ',
        tenantId: 1,
        tenantName: 'Сино',
        role: 'center_admin',
        token: 'tok',
        refreshToken: '',
      ));

    await tester.pumpWidget(MaterialApp(
      builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showCenterChatSheet(ctx, state,
                  childName: 'Амина', children: const ['Амина', 'Рустам']),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chatChildSelector')), findsNothing);
  });
}
