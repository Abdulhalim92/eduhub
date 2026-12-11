import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/outbox/outbox.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/role_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/parent/parent_ratings_section.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _child = ParentChildSummary(
  id: 101,
  name: 'Амина',
  groupName: 'English A2',
  branchName: 'Центр',
  coins: 0,
  attendancePct: 90,
  lessonsLeft: 5,
  lastStatus: 'present',
  recentGrades: [],
);

const _session = MobileSession(
  accountId: 1,
  phone: '+992',
  name: 'Родитель',
  tenantId: 2,
  tenantName: 'Умед Плюс',
  role: 'parent',
  token: 'tok',
  refreshToken: '',
);

void main() {
  group('MockEduRepository: оценки центра/курса', () {
    test('отправка, список, запрет повтора (однократно)', () async {
      final repo = MockEduRepository();
      expect(
          await repo.listParentRatings(centerId: 2, token: 't'), isEmpty);

      await repo.submitParentRating(
        centerId: 2,
        targetKind: 'center',
        targetRef: 'center:2',
        targetLabel: 'Умед Плюс',
        stars: 5,
        comment: 'Отлично',
        token: 't',
      );
      final list = await repo.listParentRatings(centerId: 2, token: 't');
      expect(list.length, 1);
      expect(list.first.stars, 5);

      // Повтор по той же цели запрещён.
      await expectLater(
        repo.submitParentRating(
          centerId: 2,
          targetKind: 'center',
          targetRef: 'center:2',
          targetLabel: 'Умед Плюс',
          stars: 3,
          token: 't',
        ),
        throwsA(isA<ApiException>()),
      );

      // Другая цель (курс) добавляется.
      await repo.submitParentRating(
        centerId: 2,
        targetKind: 'course',
        targetRef: 'course:English A2',
        targetLabel: 'English A2',
        stars: 4,
        token: 't',
      );
      expect(
          (await repo.listParentRatings(centerId: 2, token: 't')).length, 2);
    });
  });

  group('ParentRatingsSection (виджет)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
    });

    testWidgets('оценка центра: звёзды + отправка → сохранено',
        (tester) async {
      final state = AppState(
        preferences: AppPreferences(sessionStore: MemorySessionStore()),
        outbox: Outbox(store: MemoryOutboxStore()),
      )..debugSetSession(_session);

      await tester.pumpWidget(MaterialApp(
        builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ParentRatingsSection(appState: state, child: _child),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ratingCenter')), findsOneWidget);
      // Пятая звезда центра.
      final centerStars = find.descendant(
        of: find.byKey(const Key('ratingCenter')),
        matching: find.byIcon(Icons.star_outline_rounded),
      );
      await tester.tap(centerStars.at(4));
      await tester.pumpAndSettle();

      final submit = find.descendant(
        of: find.byKey(const Key('ratingCenter')),
        matching: find.byKey(const Key('submitRating')),
      );
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(find.text('Ваша оценка сохранена'), findsOneWidget);
    });
  });
}
