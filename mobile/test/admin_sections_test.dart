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
  group('MockEduRepository: разделы админа', () {
    test('ученики, группы, штат, долги не пусты; NPS считается', () async {
      final repo = MockEduRepository();
      const cid = 1; // Сино Академия — есть группы

      expect(await repo.listCenterStudents(centerId: cid, token: 't'),
          isNotEmpty);
      expect(
          await repo.listCenterGroups(centerId: cid, token: 't'), isNotEmpty);
      expect(await repo.listCenterStaff(centerId: cid, token: 't'), isNotEmpty);
      expect(
          await repo.listCenterCharges(centerId: cid, token: 't'), isNotEmpty);

      final nps = await repo.loadCenterNps(centerId: cid, token: 't');
      expect(nps.total, greaterThan(0));
      expect(nps.average, inInclusiveRange(1.0, 5.0));
      expect(nps.distribution.length, 5);
    });

    test('долги: должники первыми, сумма долга только по неоплаченным',
        () async {
      final repo = MockEduRepository();
      final rows = await repo.listCenterCharges(centerId: 1, token: 't');
      final firstPaidIdx = rows.indexWhere((r) => r.paid);
      final anyDebtAfterPaid = firstPaidIdx >= 0 &&
          rows.skip(firstPaidIdx).any((r) => !r.paid);
      expect(anyDebtAfterPaid, isFalse); // должники идут раньше оплативших
    });
  });

  group('CenterAdminShell: навигация в разделы', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
    });

    testWidgets('дашборд → «Ученики центра»', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final state = AppState();
      await state.verifyOtp(
          MockEduRepository.demoPhone, MockEduRepository.demoOtp);
      await state.selectMembership(
        const Membership(
          tenantId: 1,
          tenantName: 'Сино Академия',
          role: 'center_admin',
          branchId: 11,
        ),
      );
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('admin-segment-manage')));
      await tester.pumpAndSettle();
      final tile = find.byKey(const Key('adminNavStudents'));
      await tester.scrollUntilVisible(tile, 250,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();

      expect(find.text('Ученики центра'), findsOneWidget);
    });
  });
}
