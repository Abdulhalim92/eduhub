import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/outbox/outbox.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/parent/parent_child_badges.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Достижения ребёнка', () {
    test('listChildBadges: набор значков, число открытых зависит от ребёнка',
        () async {
      final repo = MockEduRepository();
      final b101 = await repo.listChildBadges(centerId: 1, childId: 101, token: 't');
      final b102 = await repo.listChildBadges(centerId: 1, childId: 102, token: 't');
      expect(b101, isNotEmpty);
      expect(b101.where((b) => b.unlocked).length, 1 + 101 % 3);
      expect(b102.where((b) => b.unlocked).length, 1 + 102 % 3);
    });

    testWidgets('виджет показывает достижения ребёнка', (tester) async {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
      final state = AppState(
        preferences: AppPreferences(sessionStore: MemorySessionStore()),
        outbox: Outbox(store: MemoryOutboxStore()),
      )..debugSetSession(const MobileSession(
          accountId: 1,
          phone: '+992',
          name: 'Родитель',
          tenantId: 1,
          tenantName: 'Сино',
          role: 'parent',
          token: 'tok',
          refreshToken: '',
        ));

      await tester.pumpWidget(MaterialApp(
        builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ParentChildBadges(appState: state, childId: 101),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Достижения ребёнка'), findsOneWidget);
      expect(find.text('Отличная посещаемость'), findsOneWidget);
    });
  });

  group('Каталог: сортировка по дате', () {
    test('у части филиалов есть дата набора, у части — нет', () async {
      final repo = MockEduRepository();
      final branches = await repo.listCatalogBranches();
      expect(branches.any((b) => b.nextIntakeDate != null), isTrue);
      expect(branches.any((b) => b.nextIntakeDate == null), isTrue);
    });

    test('сортировка по дате: ранний набор первым, без даты — в конце', () async {
      final repo = MockEduRepository();
      final branches = await repo.listCatalogBranches()
        ..sort((a, b) {
          final da = a.nextIntakeDate;
          final db = b.nextIntakeDate;
          if (da == null && db == null) return 0;
          if (da == null) return 1;
          if (db == null) return -1;
          return da.compareTo(db);
        });
      // Первый — с датой, последний — без даты.
      expect(branches.first.nextIntakeDate, isNotNull);
      expect(branches.last.nextIntakeDate, isNull);
    });
  });
}
