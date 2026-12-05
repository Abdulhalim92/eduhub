import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/finance/charge_logic.dart';
import 'package:liniya_mobile/core/finance/luhn.dart';
import 'package:liniya_mobile/core/receipt/receipt_doc.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/billing_models.dart';
import 'package:liniya_mobile/data/models/role_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/admin/payments_reconcile_screen.dart';
import 'package:liniya_mobile/features/parent/parent_payments_tab.dart';
import 'package:liniya_mobile/features/payments/amount_step_screen.dart';
import 'package:liniya_mobile/features/payments/charge_picker_screen.dart';
import 'package:liniya_mobile/features/payments/payment_widgets.dart';
import 'package:liniya_mobile/features/payments/receipt_screen.dart';
import 'package:liniya_mobile/features/student/student_charges_screen.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:liniya_mobile/l10n/app_strings.dart';

Future<AppState> login(MockEduRepository repo,
    {required String role, int tenant = 2}) async {
  final state = AppState(initialRepository: repo);
  await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
  await state.selectMembership(Membership(
      tenantId: tenant,
      tenantName: tenant == 1 ? 'Сино Академия' : 'Умед Плюс',
      role: role,
      branchId: tenant == 1 ? 11 : 21));
  return state;
}

Widget host(AppState s, Widget child) => MaterialApp(
      builder: (context, nav) => L10n(strings: s.strings, child: nav!),
      home: child,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  Future<void> big(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester) => tester.pumpAndSettle();

  Future<void> tapKey(WidgetTester tester, String key) async {
    final f = find.byKey(Key(key));
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  MonthlyCharge currentCharge(AppState s, int childId, {String? group}) =>
      s.payments.charges.firstWhere((c) =>
          c.childId == childId &&
          c.period == periodOf(DateTime.now()) &&
          (group == null || c.groupName == group));

  Future<AppState> parentWithCharges(MockEduRepository repo) async {
    final state = await login(repo, role: 'parent');
    await state.payments.refresh();
    return state;
  }

  group('вкладка «Оплаты» родителя', () {
    testWidgets('помесячные начисления, статусы, две группы и пагинация 10', (tester) async {
      await big(tester);
      final state = await login(MockEduRepository(), role: 'parent');
      await tester.pumpWidget(host(state, Scaffold(body: ParentPaymentsTab(appState: state))));
      await settle(tester);

      expect(find.byKey(const Key('totalDue')), findsOneWidget);
      expect(find.byType(ChargeCard), findsNWidgets(10), reason: 'страница по 10');
      final total = state.payments.charges.length;
      expect(total, greaterThan(10));
      expect(find.byKey(const Key('paginatorCaption')), findsOneWidget);
      expect(find.text('1–10 из $total'), findsOneWidget);

      // Нет слов про уроки и абонемент.
      expect(find.textContaining('бонемент'), findsNothing);
      expect(find.textContaining('оплаченных занят'), findsNothing);

      // Вторая страница.
      await tapKey(tester, 'paginatorNext');
      await settle(tester);
      expect(find.byType(ChargeCard), findsNWidgets(total - 10));

      // Фильтр по ребёнку: две группы Мадины — отдельные начисления за один месяц.
      await tester.tap(find.byKey(const Key('child_106')));
      await settle(tester);
      expect(find.textContaining('Английский A2'), findsWidgets);
      expect(find.textContaining('Алгебра'), findsWidgets);
      expect(find.byKey(const Key('resetFilters')), findsOneWidget);
      await tester.tap(find.byKey(const Key('resetFilters')));
      await settle(tester);
      expect(find.byKey(const Key('resetFilters')), findsNothing);
    });

    testWidgets('строки начисления: скидка, баллы, остаток и лишний остаток', (tester) async {
      await big(tester);
      final state = await login(MockEduRepository(), role: 'parent');
      await tester.pumpWidget(host(state, Scaffold(body: ParentPaymentsTab(appState: state))));
      await settle(tester);
      await tester.tap(find.byKey(const Key('child_106')));
      await settle(tester);
      expect(find.textContaining('Скидка'), findsWidgets);
      expect(find.text('Оплачено баллами'), findsWidgets);
      expect(find.text('Остаток'), findsWidgets);
    });

    testWidgets('сегменты «Платежи» и «Квитанции»: статус, способ, «не фискальный документ»',
        (tester) async {
      await big(tester);
      final state = await login(MockEduRepository(), role: 'parent');
      await tester.pumpWidget(host(state, Scaffold(body: ParentPaymentsTab(appState: state))));
      await settle(tester);
      await tester.tap(find.textContaining('Квитанции'));
      await settle(tester);
      expect(find.text('Не фискальный документ'), findsWidgets);
      expect(find.text('Сверен'), findsWidgets);
      await tester.tap(find.textContaining('Платежи'));
      await settle(tester);
      expect(find.text('Сверен'), findsWidgets);
    });
  });

  group('мастер оплаты', () {
    testWidgets('выбор начисления для оплаты показывает только неоплаченные месяцы', (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      await tester.pumpWidget(host(state, ChargePickerScreen(appState: state)));
      await settle(tester);
      final open = state.payments.charges.where((c) => c.isOpen).length;
      expect(find.byType(ChargeCard), findsNWidgets(open));
      await tester.tap(find.byType(ChargeCard).first);
      await settle(tester);
      expect(find.text('Сумма платежа'), findsOneWidget);
    });

    testWidgets('сумма: весь остаток, своя сумма, предупреждение о переплате, ошибки', (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      final c = currentCharge(state, 101);
      await tester.pumpWidget(host(state, AmountStepScreen(appState: state, charge: c)));
      await settle(tester);

      expect(find.text('Весь остаток'), findsOneWidget);
      expect(find.byKey(const Key('amountContinue')), findsOneWidget);
      await tester.tap(find.byKey(const Key('amountCustom')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('amountField')), '0,5');
      await tester.pump();
      expect(find.text('Минимум 1 сомони'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('amountField')), '999999');
      await tester.pump();
      expect(find.textContaining('Не больше 100 000'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('amountField')), '${c.remainingDirams ~/ 100 + 70}');
      await tester.pump();
      expect(find.byKey(const Key('overpayWarning')), findsOneWidget);
      expect(find.textContaining('не распределится'), findsOneWidget);
    });

    testWidgets('баллы: слайдер, строка суммы, отдельная строка в итоге', (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      final c = currentCharge(state, 101);
      await tester.pumpWidget(host(state, AmountStepScreen(appState: state, charge: c)));
      await settle(tester);
      await tester.tap(find.byKey(const Key('usePoints')));
      await settle(tester);
      expect(find.byKey(const Key('pointsSlider')), findsOneWidget);
      expect(find.byKey(const Key('pointsSummary')), findsOneWidget);
      expect(find.text('Баллами'), findsOneWidget);
    });

    testWidgets('способы оплаты центра: показываются только включённые', (tester) async {
      await big(tester);
      final repo = MockEduRepository();
      final state = await parentWithCharges(repo);
      final c = currentCharge(state, 101);
      await tester.pumpWidget(host(state, AmountStepScreen(appState: state, charge: c)));
      await settle(tester);
      await tapKey(tester, 'amountContinue');
      expect(find.byKey(const Key('method_acquiring')), findsOneWidget);
      expect(find.byKey(const Key('method_p2p')), findsOneWidget);
      expect(find.byKey(const Key('method_cash')), findsOneWidget);

      // Центр включил только кассу.
      await tester.pumpWidget(const SizedBox());
      repo.paymentStore.updateSettings(
          c.centerId,
          const CenterPaymentSettings(centerName: 'Центр', enabledMethods: {PayMethod.cash}));
      await tester.pumpWidget(host(state, AmountStepScreen(appState: state, charge: c)));
      await settle(tester);
      await tapKey(tester, 'amountContinue');
      expect(find.byKey(const Key('method_acquiring')), findsNothing);
      expect(find.byKey(const Key('method_p2p')), findsNothing);
      expect(find.byKey(const Key('method_cash')), findsOneWidget);
    });

    Future<void> toCard(WidgetTester tester, AppState state, MonthlyCharge c) async {
      await tester.pumpWidget(host(state, AmountStepScreen(appState: state, charge: c)));
      await settle(tester);
      await tapKey(tester, 'amountContinue');
      await tapKey(tester, 'method_acquiring');
    }

    Future<void> fillCard(WidgetTester tester, String number,
        {String expiry = '1230', String cvc = '123'}) async {
      await tester.enterText(find.byKey(const Key('cardNumber')), number);
      await tester.enterText(find.byKey(const Key('cardExpiry')), expiry);
      await tester.enterText(find.byKey(const Key('cardCvc')), cvc);
      await tester.enterText(find.byKey(const Key('cardHolder')), 'TEST HOLDER');
      await tester.pump();
    }

    testWidgets('карта: проверка Луна, срока и CVC в форме', (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      await toCard(tester, state, currentCharge(state, 101));
      await fillCard(tester, '4242424242424243', expiry: '0120', cvc: '12');
      await tapKey(tester, 'cardPay');
      expect(find.text('Неверный номер карты'), findsOneWidget);
      expect(find.text('Проверьте срок действия'), findsOneWidget);
      expect(find.text('3 цифры'), findsOneWidget);
    });

    testWidgets('карта: успех → «Платёж принят» сразу, квитанция и долг обновлены', (tester) async {
      await big(tester);
      final repo = MockEduRepository();
      final state = await parentWithCharges(repo);
      final c = currentCharge(state, 101);
      await toCard(tester, state, c);
      await fillCard(tester, kTestCardSuccess);
      await tapKey(tester, 'cardPay');
      expect(find.byKey(const Key('statusTitle')), findsOneWidget);
      expect(find.text('Платёж принят'), findsWidgets);
      expect(find.byKey(const Key('receiptInfo')), findsOneWidget);
      expect(state.payments.chargeById(c.id)!.remainingDirams, 0);
      expect(state.payments.chargeById(c.id)!.status, ChargeStatus.paid);
      // Демо-кнопка в mock есть: можно довести до «Сверен».
      expect(find.byKey(const Key('emulateConfirm')), findsOneWidget);
    });

    testWidgets('карта: отказ банка показывает ошибку и не создаёт платёж', (tester) async {
      await big(tester);
      final repo = MockEduRepository();
      final state = await parentWithCharges(repo);
      final c = currentCharge(state, 101);
      final before = state.payments.payments.length;
      await toCard(tester, state, c);
      await fillCard(tester, kTestCardDeclined);
      await tapKey(tester, 'cardPay');
      expect(find.byKey(const Key('cardError')), findsOneWidget);
      expect(find.textContaining('Банк отклонил'), findsOneWidget);
      await state.payments.refresh();
      expect(state.payments.payments.length, before);
    });

    testWidgets('карта: 3-D Secure — экран кода, неверный код, затем успех', (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      final c = currentCharge(state, 101);
      await toCard(tester, state, c);
      await fillCard(tester, kTestCard3ds);
      await tapKey(tester, 'cardPay');
      expect(find.text('Подтверждение 3-D Secure'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('threeDsCode')), '000000');
      await tester.pump();
      await tapKey(tester, 'threeDsConfirm');
      expect(find.text('Неверный код 3-D Secure'), findsOneWidget);
      await tapKey(tester, 'cardPay');
      await tester.enterText(find.byKey(const Key('threeDsCode')), kTestThreeDsCode);
      await tester.pump();
      await tapKey(tester, 'threeDsConfirm');
      expect(find.text('Платёж принят'), findsWidgets);
    });

    testWidgets('двойное нажатие «Оплатить» не создаёт второй платёж', (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      final c = currentCharge(state, 101);
      final before = state.payments.payments.length;
      await toCard(tester, state, c);
      await fillCard(tester, kTestCardSuccess);
      final pay = find.byKey(const Key('cardPay'));
      await tester.ensureVisible(pay);
      await tester.pumpAndSettle();
      await tester.tap(pay);
      await tester.tap(pay, warnIfMissed: false); // второй тап до перерисовки
      await settle(tester);
      await state.payments.refresh();
      expect(state.payments.payments.length, before + 1);
      expect(state.payments.chargeById(c.id)!.paidMoneyDirams,
          c.paidMoneyDirams + c.remainingDirams,
          reason: 'деньги засчитаны один раз');
    });

    Future<void> toTransfer(WidgetTester tester, AppState state, MonthlyCharge c,
        {int? moneyDirams}) async {
      await tester.pumpWidget(host(state, AmountStepScreen(appState: state, charge: c)));
      await settle(tester);
      await tapKey(tester, 'amountContinue');
      await tapKey(tester, 'method_p2p');
    }

    Future<void> fillTransfer(WidgetTester tester, String tx, {String last4 = '4417'}) async {
      await tester.enterText(find.byKey(const Key('txNo')), tx);
      await tester.enterText(find.byKey(const Key('cardLast4')), last4);
      await tester.pump();
    }

    testWidgets('перевод: реквизиты с копированием, платёж «Ожидает подтверждения центром»',
        (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      final c = currentCharge(state, 101);
      await toTransfer(tester, state, c);
      expect(find.text('Реквизиты'), findsOneWidget);
      expect(find.textContaining('Рахимов'), findsWidgets);
      expect(find.textContaining('Оплата обучения: Алишер Рахимов'), findsOneWidget);
      final copyBtn = find.byKey(const Key('copyAccount'));
      await tester.ensureVisible(copyBtn);
      await tester.pumpAndSettle();
      await tester.tap(copyBtn);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Скопировано'), findsOneWidget);

      await tapKey(tester, 'transferSubmit');
      expect(find.textContaining('номер транзакции'), findsOneWidget,
          reason: 'без номера отправить нельзя');
      await fillTransfer(tester, 'TXN-778899');
      await tapKey(tester, 'transferSubmit');
      expect(find.text('Платёж создан'), findsOneWidget);
      expect(find.text('Ожидает подтверждения центром'), findsWidgets);
      expect(state.payments.chargeById(c.id)!.remainingDirams, c.remainingDirams,
          reason: 'до подтверждения долг не меняется');
      expect(state.payments.chargeById(c.id)!.pendingDirams, greaterThan(0));
    });

    testWidgets('перевод: дубль номера транзакции в центре — локализованная ошибка',
        (tester) async {
      await big(tester);
      final repo = MockEduRepository();
      final state = await parentWithCharges(repo);
      final c = currentCharge(state, 101);
      // Номер уже занят в том же центре.
      await state.payments.submitTransfer(c,
          amountDirams: 5000,
          points: 0,
          idempotencyKey: 'pre',
          txNo: 'DUP-1',
          cardLast4: '1111',
          transferDate: DateTime.now());
      final other = currentCharge(state, 106, group: 'Алгебра 9-класс Профи');
      await toTransfer(tester, state, other);
      await fillTransfer(tester, 'dup-1');
      await tapKey(tester, 'transferSubmit');
      expect(find.textContaining('уже использован в центре'), findsOneWidget);
      expect(find.text('Статус платежа'), findsNothing);
    });

    testWidgets('наличные: код кассира, адрес, заявка, демо-подтверждение и данные квитанции',
        (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      final c = currentCharge(state, 101);
      await tester.pumpWidget(host(state, AmountStepScreen(appState: state, charge: c)));
      await settle(tester);
      await tapKey(tester, 'amountContinue');
      await tapKey(tester, 'method_cash');
      expect(find.byKey(const Key('cashCode')), findsOneWidget);
      expect(find.text(demoCashCode(c.id)), findsOneWidget);
      expect(find.textContaining('Рудаки'), findsOneWidget);
      expect(find.text('Часы работы'), findsOneWidget);
      await tapKey(tester, 'cashCreate');
      expect(find.text('Платёж создан'), findsOneWidget);
      expect(find.text('Ожидает внесения в кассу'), findsWidgets);
      expect(find.byKey(const Key('statusCashCode')), findsOneWidget);
      expect(find.byKey(const Key('receiptInfo')), findsNothing, reason: 'квитанции ещё нет');

      await tapKey(tester, 'emulateConfirm');
      expect(find.text('Платёж сверен центром'), findsOneWidget);
      expect(find.byKey(const Key('receiptInfo')), findsOneWidget);
      expect(find.text('Нигина Хасанова'), findsWidgets);
      expect(find.text('Кассир'), findsOneWidget);
      expect(find.text('Смена'), findsOneWidget);
      expect(find.text('Дата и время'), findsOneWidget);
      expect(find.byKey(const Key('receiptNumberValue')), findsOneWidget);
      expect(state.payments.chargeById(c.id)!.remainingDirams, 0);

      // Уведомление родителю пришло.
      final notes = await state.repo.listNotifications(
          centerId: 2, role: 'parent', token: state.session!.token);
      expect(notes.any((n) => n.title.contains('Платёж сверен')), isTrue);

      // Квитанция открывается внутри приложения.
      await tapKey(tester, 'openReceipt');
      expect(find.byKey(const Key('receiptPaper')), findsOneWidget);
      expect(find.text('Не фискальный документ'), findsOneWidget);
    });

    testWidgets('переплата показывается на статусе платежа отдельной строкой', (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      final c = currentCharge(state, 101);
      await tester.pumpWidget(host(state, AmountStepScreen(appState: state, charge: c)));
      await settle(tester);
      await tester.tap(find.byKey(const Key('amountCustom')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('amountField')), '${c.remainingDirams ~/ 100 + 20}');
      await tester.pump();
      await tapKey(tester, 'amountContinue');
      await tapKey(tester, 'method_acquiring');
      await fillCard(tester, kTestCardSuccess);
      await tapKey(tester, 'cardPay');
      expect(find.byKey(const Key('paymentOverpay')), findsOneWidget);
      expect(find.byKey(const Key('chargeOverpayment')), findsOneWidget);
    });
  });

  group('сверка платежей в кабинете центра', () {
    Future<(MockEduRepository, AppState, AppState)> world() async {
      final repo = MockEduRepository();
      final parent = await parentWithCharges(repo);
      final admin = await login(repo, role: 'center_admin', tenant: 1);
      return (repo, parent, admin);
    }

    testWidgets('список требует действия; сверка, отказ с причиной, сторно', (tester) async {
      await big(tester);
      final (_, parent, admin) = await world();
      final c = currentCharge(parent, 101);
      final p2p = await parent.payments.submitTransfer(c,
          amountDirams: 5000,
          points: 0,
          idempotencyKey: 'a1',
          txNo: 'ADM-001',
          cardLast4: '4417',
          transferDate: DateTime.now());
      final cash = await parent.payments
          .requestCash(c, amountDirams: 4000, points: 0, idempotencyKey: 'a2');

      await tester.pumpWidget(host(admin, PaymentsReconcileScreen(appState: admin)));
      await settle(tester);
      expect(find.byKey(Key('reconcileRow_${p2p.id}')), findsOneWidget);
      expect(find.byKey(Key('reconcileRow_${cash.id}')), findsOneWidget);
      expect(find.text('Ожидает подтверждения центром'), findsWidgets);
      expect(find.text('Ожидает внесения в кассу'), findsWidgets);

      // Сверка p2p → «Сверен», строка уходит из «Требуют действия».
      await tapKey(tester, 'reconcile_${p2p.id}');
      expect(find.byKey(Key('reconcileRow_${p2p.id}')), findsNothing);
      expect(admin.payments, isNotNull);
      await tester.tap(find.byKey(const Key('reconcileFilter_reconciled')));
      await settle(tester);
      expect(find.byKey(Key('reconcileRow_${p2p.id}')), findsOneWidget);
      expect(find.text('Сверен'), findsWidgets);

      // Сторно требует причину.
      await tester.tap(find.byKey(Key('paymentMenu_${p2p.id}')));
      await settle(tester);
      await tester.tap(find.byKey(Key('menuReverse_${p2p.id}')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('reasonOk')));
      await settle(tester);
      expect(find.text('Укажите причину'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('reasonField')), 'Ошибка при вводе суммы');
      await tester.tap(find.byKey(const Key('reasonOk')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('reconcileFilter_closed')));
      await settle(tester);
      expect(find.text('Сторнирован'), findsWidgets);

      // Отказ по ожидающему наличному платежу с причиной.
      await tester.tap(find.byKey(const Key('reconcileReset')));
      await settle(tester);
      await tester.tap(find.byKey(Key('paymentMenu_${cash.id}')));
      await settle(tester);
      await tester.tap(find.byKey(Key('menuReject_${cash.id}')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('reasonField')), 'Не пришёл в кассу');
      await tester.tap(find.byKey(const Key('reasonOk')));
      await settle(tester);
      expect(find.byKey(Key('reconcileRow_${cash.id}')), findsNothing);
      await tester.tap(find.byKey(const Key('reconcileFilter_closed')));
      await settle(tester);
      expect(find.text('Отклонён'), findsWidgets);
      expect(find.textContaining('Не пришёл в кассу'), findsOneWidget);
    });

    testWidgets('наличные вносит кассир; собственную сверку нужно подтвердить', (tester) async {
      await big(tester);
      final (_, parent, admin) = await world();
      final c = currentCharge(parent, 101);
      final cash = await parent.payments
          .requestCash(c, amountDirams: 4000, points: 0, idempotencyKey: 'self');
      await tester.pumpWidget(host(admin, PaymentsReconcileScreen(appState: admin)));
      await settle(tester);

      await tapKey(tester, 'recordCash_${cash.id}');
      await tester.tap(find.byKey(const Key('recordCashOk')));
      await settle(tester);
      expect(find.byKey(Key('reconcile_${cash.id}')), findsOneWidget,
          reason: 'после внесения платёж «Принят» и ждёт сверки');

      // Вносил тот же человек: нужно подтверждение «я проверил поступление».
      await tapKey(tester, 'reconcile_${cash.id}');
      expect(find.text('Самосверка'), findsOneWidget);
      expect(tester.widget<TextButton>(find.byKey(const Key('selfConfirmOk'))).onPressed, isNull);
      await tester.tap(find.byKey(const Key('selfConfirmCheck')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('selfConfirmOk')));
      await settle(tester);
      expect(find.byKey(Key('reconcileRow_${cash.id}')), findsNothing);
      await tester.tap(find.byKey(const Key('reconcileFilter_reconciled')));
      await settle(tester);
      expect(find.textContaining('самосверка'), findsWidgets);
    });

    testWidgets('пустое состояние и «Сбросить фильтры»', (tester) async {
      await big(tester);
      final (_, _, admin) = await world();
      await tester.pumpWidget(host(admin, PaymentsReconcileScreen(appState: admin)));
      await settle(tester);
      await tester.tap(find.byKey(const Key('reconcileFilter_closed')));
      await settle(tester);
      expect(find.text('Платежей, требующих действия, нет'), findsOneWidget);
      expect(find.byKey(const Key('reconcileReset')), findsOneWidget);
      await tester.tap(find.byKey(const Key('reconcileReset')));
      await settle(tester);
      expect(find.byKey(const Key('reconcileReset')), findsNothing);
    });
  });

  group('демо-кнопка и режим', () {
    test('«Эмулировать подтверждение» доступна только в mock-режиме', () async {
      final mock = AppState(initialRepository: MockEduRepository());
      expect(mock.payments.canEmulateCenter, isTrue);
      final api = AppState(initialMode: DataMode.api);
      expect(api.payments.canEmulateCenter, isFalse);
    });
  });

  group('квитанция внутри приложения', () {
    PaymentReceiptFactory factory = PaymentReceiptFactory();

    testWidgets('лист читается без скачивания; «Скачать PDF» отдаёт PDF, «Поделиться» тоже',
        (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      final receipt = factory.make();
      final sunk = <(Uint8List, String)>[];
      Future<Uint8List> builder(ReceiptDoc doc) async =>
          Uint8List.fromList('%PDF-1.7 test ${doc.number}'.codeUnits);
      await tester.pumpWidget(host(
          state,
          ReceiptScreen(
            receipt: receipt,
            pdfBuilder: builder,
            pdfSink: (bytes, name) async => sunk.add((bytes, name)),
          )));
      await settle(tester);

      expect(find.byKey(const Key('receiptPaper')), findsOneWidget);
      expect(find.textContaining('R-2-2026-000009'), findsWidgets);
      expect(find.text('Не фискальный документ'), findsOneWidget);
      expect(find.text('Кассир'), findsOneWidget);
      expect(find.text('Скачать PDF'), findsOneWidget);
      expect(find.text('Поделиться'), findsOneWidget);
      expect(sunk, isEmpty, reason: 'читать квитанцию можно без скачивания');

      await tester.tap(find.byKey(const Key('receiptDownload')));
      await settle(tester);
      expect(sunk.length, 1);
      expect(String.fromCharCodes(sunk.first.$1.take(4)), '%PDF');
      expect(sunk.first.$2, 'receipt-R-2-2026-000009.pdf');

      await tester.tap(find.byKey(const Key('receiptShare')));
      await settle(tester);
      expect(sunk.length, 2);
    });

    testWidgets('ошибка подготовки PDF показывает сообщение, а не падает', (tester) async {
      await big(tester);
      final state = await parentWithCharges(MockEduRepository());
      await tester.pumpWidget(host(
          state,
          ReceiptScreen(
            receipt: factory.make(),
            pdfBuilder: (_) async => throw StateError('boom'),
            pdfSink: (_, __) async {},
          )));
      await settle(tester);
      await tester.tap(find.byKey(const Key('receiptDownload')));
      await settle(tester);
      expect(find.text('Не удалось подготовить PDF'), findsOneWidget);
    });
  });

  group('ученик', () {
    testWidgets('начисления ученика: статус, две группы не нужны, оплату вносит родитель',
        (tester) async {
      await big(tester);
      final repo = MockEduRepository();
      final state = await login(repo, role: 'student', tenant: 3);
      await tester.pumpWidget(host(state, StudentChargesScreen(appState: state)));
      await settle(tester);
      expect(find.byType(ChargeCard), findsWidgets);
      expect(find.textContaining('Оплату вносит родитель'), findsOneWidget);
      expect(find.textContaining('бонемент'), findsNothing);
      await tester.tap(find.byKey(const Key('studentFilterOpen')));
      await settle(tester);
      for (final w in tester.widgetList<ChargeCard>(find.byType(ChargeCard))) {
        expect(w.charge.isOpen, isTrue);
      }
    });
  });
}

/// Квитанция для проверки экрана просмотра.
class PaymentReceiptFactory {
  PaymentReceipt make() => PaymentReceipt(
        id: 9,
        receiptNumber: 'R-2-2026-000009',
        centerName: 'Умед Плюс',
        childName: 'Дилшод',
        title: 'English Kids A1 · 2026-12',
        originalAmountDirams: 42000,
        pointsDiscountDirams: 0,
        paidAmountDirams: 42000,
        methodLabel: 'Наличные в кассе',
        paidAt: DateTime(2026, 12, 4, 10, 15),
        status: PaymentStatus.reconciled,
        method: PayMethod.cash,
        groupName: 'English Kids A1',
        period: '2026-12',
        cashierName: 'Нигина Хасанова',
        shiftLabel: 'Смена 4.12, день',
        paymentId: 3,
      );
}
