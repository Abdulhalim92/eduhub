import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/outbox/outbox.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/profile_models.dart';
import 'package:liniya_mobile/features/shared/profile_edit_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _session = MobileSession(
  accountId: 7,
  phone: '+992 90 555 01 01',
  name: 'Из сессии',
  tenantId: 3,
  tenantName: 'Центр',
  role: 'teacher',
  teacherId: 11,
  token: 'tok',
  refreshToken: '',
);

AppState _newState() => AppState(
      preferences: AppPreferences(sessionStore: MemorySessionStore()),
      outbox: Outbox(store: MemoryOutboxStore()),
    )..debugSetSession(_session);

void main() {
  group('UserProfile (модель)', () {
    test('round-trip JSON сохраняет поля', () {
      final p = UserProfile(
        displayName: 'Алиша',
        avatarKind: AvatarKind.preset,
        avatarPresetId: 3,
        email: 'a@b.tj',
        city: 'Душанбе',
        birthDate: DateTime(2005, 6, 15),
        about: 'Люблю математику',
      );
      final back = UserProfile.decode(p.encode());
      expect(back.displayName, 'Алиша');
      expect(back.avatarKind, AvatarKind.preset);
      expect(back.avatarPresetId, 3);
      expect(back.email, 'a@b.tj');
      expect(back.city, 'Душанбе');
      expect(back.birthDate, DateTime(2005, 6, 15));
      expect(back.about, 'Люблю математику');
    });

    test('повреждённое значение декодируется в пустой профиль', () {
      expect(UserProfile.decode('не json').isEmpty, isTrue);
      expect(UserProfile.decode('').isEmpty, isTrue);
    });

    test('copyWith очищает фото и дату', () {
      const p = UserProfile(
        avatarKind: AvatarKind.photo,
        avatarPhotoBase64: 'AAAA',
      );
      final cleared = p.copyWith(
        avatarKind: AvatarKind.none,
        clearPhoto: true,
      );
      expect(cleared.avatarPhotoBase64, isNull);
      expect(cleared.avatarKind, AvatarKind.none);
    });
  });

  group('AppPreferences: профиль по аккаунту', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('сохранение и чтение по accountId, изоляция аккаунтов', () async {
      final prefs = AppPreferences(sessionStore: MemorySessionStore());
      const profile = UserProfile(displayName: 'Первый', city: 'Худжанд');

      expect(await prefs.loadProfile(1), isNull);
      await prefs.saveProfile(1, profile);

      final loaded = await prefs.loadProfile(1);
      expect(loaded?.displayName, 'Первый');
      expect(loaded?.city, 'Худжанд');
      // Другой аккаунт профиля не видит.
      expect(await prefs.loadProfile(2), isNull);
    });
  });

  group('AppState: профиль', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
    });

    test('updateProfile: имя переопределяет session.name, редактирование в mock',
        () async {
      final state = _newState();
      expect(state.effectiveName, 'Из сессии');
      expect(state.canEditProfile, isTrue);

      await state.updateProfile(const UserProfile(displayName: 'Новое имя'));
      expect(state.effectiveName, 'Новое имя');
      expect(state.profile.displayName, 'Новое имя');
    });

    test('logout очищает профиль', () async {
      final state = _newState();
      await state.updateProfile(const UserProfile(displayName: 'X'));
      state.logout();
      expect(state.profile.isEmpty, isTrue);
    });
  });

  group('ProfileEditScreen (виджет)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
    });

    testWidgets('ввод имени и выбор пресета сохраняются в профиль',
        (tester) async {
      final state = _newState();

      await tester.pumpWidget(MaterialApp(
        builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProfileEditScreen(appState: state),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // Первое поле формы — отображаемое имя (предзаполнено из сессии).
      await tester.enterText(find.byType(TextFormField).first, 'Алиша');
      await tester.tap(find.byKey(const Key('preset-2')));
      await tester.pump();

      await tester.scrollUntilVisible(
        find.text('Сохранить'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();

      expect(state.profile.displayName, 'Алиша');
      expect(state.profile.avatarKind, AvatarKind.preset);
      expect(state.profile.avatarPresetId, 2);
      // Вернулись на домашний экран.
      expect(find.text('open'), findsOneWidget);
    });

    Future<void> open(WidgetTester tester, AppState state) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProfileEditScreen(appState: state),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    ElevatedButton saveButton(WidgetTester tester) =>
        tester.widget<ElevatedButton>(find.byKey(const Key('saveProfile')));

    testWidgets('«Сохранить» активна только при правках; телефон подтверждён',
        (tester) async {
      await open(tester, _newState());
      expect(saveButton(tester).onPressed, isNull);
      expect(find.byKey(const Key('phoneVerified')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('aboutField')), 'Привет');
      await tester.pump();
      expect(saveButton(tester).onPressed, isNotNull);

      await tester.enterText(find.byKey(const Key('aboutField')), '');
      await tester.pump();
      expect(saveButton(tester).onPressed, isNull,
          reason: 'вернули прежнее значение — правок нет');
    });

    testWidgets('назад с правками: подтверждение; «Продолжить» остаётся, «Отменить» выходит',
        (tester) async {
      await open(tester, _newState());
      await tester.enterText(find.byKey(const Key('aboutField')), 'Черновик');
      await tester.pump();

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Отменить изменения?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('keepEditing')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('aboutField')), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('discardChanges')));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('назад без правок выходит сразу', (tester) async {
      await open(tester, _newState());
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Отменить изменения?'), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('преподаватель: профессиональные поля сохраняются, опыт валидируется',
        (tester) async {
      final state = _newState();
      await open(tester, state);
      expect(find.byKey(const Key('specField')), findsOneWidget);
      expect(find.byKey(const Key('payoutMethodTile')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('expField')), '99');
      await tester.pump();
      await tester.tap(find.byKey(const Key('saveProfile')));
      await tester.pump();
      expect(find.text('От 0 до 60'), findsOneWidget);
      expect(state.profile.experienceYears, isNull);

      await tester.enterText(find.byKey(const Key('specField')), 'Математика');
      await tester.enterText(find.byKey(const Key('expField')), '7');
      await tester.pump();
      await tester.tap(find.byKey(const Key('saveProfile')));
      await tester.pumpAndSettle();
      expect(state.profile.specialization, 'Математика');
      expect(state.profile.experienceYears, 7);
    });

    testWidgets('не преподаватель: профессиональных полей и выплат нет',
        (tester) async {
      final state = AppState(
        preferences: AppPreferences(sessionStore: MemorySessionStore()),
        outbox: Outbox(store: MemoryOutboxStore()),
      )..debugSetSession(const MobileSession(
          accountId: 8,
          phone: '+992 90 111 22 33',
          name: 'Родитель',
          tenantId: 3,
          tenantName: 'Центр',
          role: 'parent',
          token: 'tok',
          refreshToken: '',
        ));
      await open(tester, state);
      expect(find.byKey(const Key('specField')), findsNothing);
      expect(find.byKey(const Key('payoutMethodTile')), findsNothing);
    });
  });
}
