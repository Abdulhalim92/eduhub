import '../core/finance/charge_logic.dart';
import '../data/models/billing_models.dart';
import 'app_strings.dart';

/// Строки помесячных начислений, приёма оплаты, квитанций и сверки (RU / TJ / EN).
/// Расширение [AppStrings] вынесено в отдельный файл, чтобы не раздувать словарь экранов.
extension PaymentStrings on AppStrings {
  // --- Общее ---
  String month(String period) => monthLabel(period, locale.code);
  String get notSpecified => tr3('не указано', 'нишон дода нашудааст', 'not specified');
  String get groupFallback => tr3('Группа', 'Гурӯҳ', 'Group');

  // --- Статусы начисления (BR-029) ---
  String chargeStatus(ChargeStatus st) => switch (st) {
        ChargeStatus.unpaid => tr3('Не оплачен', 'Пардохт нашудааст', 'Unpaid'),
        ChargeStatus.partial => tr3('Частично', 'Қисман', 'Partially paid'),
        ChargeStatus.paid => tr3('Оплачен', 'Пардохт шуд', 'Paid'),
        ChargeStatus.overdue => tr3('Просрочен', 'Мӯҳлаташ гузаштааст', 'Overdue'),
      };

  // --- Статусы платежа (CTR-FIN-020, CTR-FIN-070) ---
  String paymentStatus(PaymentStatus st) => switch (st) {
        PaymentStatus.awaitingCenter => tr3('Ожидает подтверждения центром',
            'Интизори тасдиқи марказ', 'Awaiting center confirmation'),
        PaymentStatus.awaitingCash => tr3('Ожидает внесения в кассу',
            'Интизори гузоштан ба касса', 'Awaiting cash desk'),
        PaymentStatus.accepted => tr3('Принят', 'Қабул шуд', 'Accepted'),
        PaymentStatus.reconciled => tr3('Сверен', 'Мутобиқ карда шуд', 'Reconciled'),
        PaymentStatus.rejected => tr3('Отклонён', 'Рад шуд', 'Rejected'),
        PaymentStatus.reversed => tr3('Сторнирован', 'Сторно шуд', 'Reversed'),
      };

  String payMethodTitle(PayMethod m) => switch (m) {
        PayMethod.card => tr3('Банковской картой (эквайринг центра)',
            'Бо корти бонкӣ (эквайринги марказ)', 'Bank card (center acquiring)'),
        PayMethod.p2p => tr3('Банковский перевод / кошелёк сотрудника',
            'Интиқоли бонкӣ / ҳамёни корманд', 'Bank transfer / staff wallet'),
        PayMethod.cash => tr3('Наличные в кассе', 'Нақд дар касса', 'Cash at the desk'),
        PayMethod.points => tr3('Баллы', 'Холҳо', 'Points'),
      };

  String payMethodShort(PayMethod m) => switch (m) {
        PayMethod.card => tr3('Карта', 'Корт', 'Card'),
        PayMethod.p2p => tr3('Перевод', 'Интиқол', 'Transfer'),
        PayMethod.cash => tr3('Наличные', 'Нақд', 'Cash'),
        PayMethod.points => tr3('Баллы', 'Холҳо', 'Points'),
      };

  String payMethodHint(PayMethod m) => switch (m) {
        PayMethod.card => tr3(
            'Платёж попадает центру напрямую и сразу получает статус «Принят».',
            'Пардохт бевосита ба марказ меравад ва фавран «Қабул шуд» мегардад.',
            'The payment goes straight to the center and is marked Accepted at once.'),
        PayMethod.p2p => tr3(
            'Переведите деньги по реквизитам и сообщите номер транзакции. Центр подтвердит поступление.',
            'Пулро аз рӯи реквизитҳо интиқол диҳед ва рақами транзаксияро нависед. Марказ тасдиқ мекунад.',
            'Send the money to the requisites and enter the transaction number. The center confirms receipt.'),
        PayMethod.cash => tr3(
            'Получите код кассира и принесите деньги в кассу. Кассир внесёт платёж.',
            'Рамзи кассирро гиред ва пулро ба касса биёред. Кассир пардохтро ворид мекунад.',
            'Get the cashier code and bring the money to the desk. The cashier records the payment.'),
        PayMethod.points => tr3('Оплата накопленными баллами.', 'Пардохт бо холҳои ҷамъшуда.',
            'Payment with collected points.'),
      };

  // --- Экраны начислений ---
  String get chargesTitle => tr3('Начисления по месяцам', 'Ҳисобҳо аз рӯи моҳ', 'Monthly charges');
  String get toPay => tr3('К оплате', 'Барои пардохт', 'To pay');
  String get openCharges => tr3('Неоплаченных месяцев', 'Моҳҳои пардохтнашуда', 'Open months');
  String get overpaymentTotalLabel =>
      tr3('Лишний остаток', 'Бақияи изофӣ', 'Leftover balance');
  String get segCharges => tr3('Начисления', 'Ҳисобҳо', 'Charges');
  String get segPayments => tr3('Платежи', 'Пардохтҳо', 'Payments');
  String get segReceipts => tr3('Квитанции', 'Квитансияҳо', 'Receipts');
  String get noChargesTitle => tr3('Начислений нет', 'Ҳисобҳо нест', 'No charges');
  String get noChargesHint => tr3('Когда центр выставит начисление за месяц, оно появится здесь.',
      'Вақте ки марказ ҳисоб мегузорад, дар ин ҷо пайдо мешавад.',
      'When the center issues a monthly charge it shows up here.');
  String get noPaymentsTitle => tr3('Платежей пока нет', 'Ҳоло пардохт нест', 'No payments yet');
  String get noPaymentsHint => tr3('Здесь будут платежи и их статусы.',
      'Дар ин ҷо пардохтҳо ва ҳолатҳои онҳо нишон дода мешаванд.',
      'Payments and their statuses will appear here.');
  String get noReceiptsTitle => tr3('Квитанций пока нет', 'Ҳоло квитансия нест', 'No receipts yet');
  String get noReceiptsHint => tr3('Квитанция появляется, когда центр принял платёж.',
      'Квитансия вақте пайдо мешавад, ки марказ пардохтро қабул кунад.',
      'A receipt appears once the center has accepted a payment.');
  String get baseAmount => tr3('Начислено', 'Ҳисоб шуд', 'Charged');
  String get discountLine => tr3('Скидка', 'Тахфиф', 'Discount');
  String get dueAmount => tr3('К оплате за месяц', 'Барои моҳ', 'Due for the month');
  String get paidMoney => tr3('Оплачено деньгами', 'Бо пул пардохт шуд', 'Paid with money');
  String get paidPoints => tr3('Оплачено баллами', 'Бо холҳо пардохт шуд', 'Paid with points');
  String get pendingLine =>
      tr3('Ждёт подтверждения центра', 'Интизори тасдиқи марказ', 'Awaiting center');
  String get remainingLine => tr3('Остаток', 'Бақия', 'Remaining');
  String get overpaymentLine =>
      tr3('Лишний остаток (на другие месяцы не переносится)',
          'Бақияи изофӣ (ба моҳҳои дигар намегузарад)',
          'Leftover (not applied to other months)');
  String get payAction => tr3('Оплатить', 'Пардохт кардан', 'Pay');
  String get payWithPointsAction => tr3('Оплатить баллами', 'Бо холҳо пардохт', 'Pay with points');
  String get paymentHistory => tr3('История платежей', 'Таърихи пардохтҳо', 'Payment history');
  String get chargeDetails => tr3('Начисление', 'Ҳисоб', 'Charge');
  String get studentIsPaidByParent => tr3('Оплату вносит родитель. Здесь виден статус начислений.',
      'Пардохтро волидайн мекунад. Дар ин ҷо ҳолати ҳисобҳо мебинед.',
      'The parent makes payments. This shows the charge status.');
  String monthlyDebt(String amount) => tr3('Долг по начислениям: $amount',
      'Қарз аз рӯи ҳисобҳо: $amount', 'Charges due: $amount');
  String get noDebt =>
      tr3('Задолженности нет', 'Қарз нест', 'Nothing due');
  String get openCharge => tr3('Открыть начисления', 'Кушодани ҳисобҳо', 'Open charges');

  // --- Выбор начисления и суммы ---
  String get payTitle => tr3('Оплата', 'Пардохт', 'Payment');
  String get chooseCharge => tr3('Что оплачиваем', 'Чиро пардохт мекунем', 'What to pay');
  String get chooseChargeHint => tr3('Выберите месяц и группу.', 'Моҳ ва гурӯҳро интихоб кунед.',
      'Choose the month and group.');
  String get nothingToPay => tr3('Все начисления оплачены', 'Ҳамаи ҳисобҳо пардохт шудаанд',
      'All charges are paid');
  String get amountTitle => tr3('Сумма платежа', 'Маблағи пардохт', 'Payment amount');
  String get fullRemainder => tr3('Весь остаток', 'Тамоми бақия', 'Full remainder');
  String get customAmount => tr3('Другая сумма', 'Маблағи дигар', 'Other amount');
  String get amountField => tr3('Сумма, сомони', 'Маблағ, сомонӣ', 'Amount, somoni');
  String get amountTooSmall => tr3('Минимум 1 сомони', 'Ҳадди ақал 1 сомонӣ', 'At least 1 somoni');
  String get amountTooLarge => tr3('Не больше 100 000 сомони за один платёж',
      'На зиёда аз 100 000 сомонӣ дар як пардохт', 'No more than 100,000 somoni per payment');
  String get amountInvalid => tr3('Введите сумму, например 120 или 120,50',
      'Маблағро ворид кунед, масалан 120 ё 120,50', 'Enter an amount like 120 or 120.50');
  String overpayWarn(String amount) => tr3(
      'Сумма больше остатка: $amount останется лишним остатком и сам на другие месяцы не распределится.',
      'Маблағ аз бақия зиёд аст: $amount ҳамчун бақияи изофӣ мемонад ва ба моҳҳои дигар тақсим намешавад.',
      'More than the remainder: $amount stays as a leftover and is not applied to other months.');
  String get usePoints => tr3('Оплатить часть баллами', 'Қисмро бо холҳо пардохт кунед',
      'Pay part with points');
  String pointsAvailable(int n, String rate) => tr3('Доступно $n б. · 1 балл = $rate',
      'Дастрас $n хол · 1 хол = $rate', '$n pts available · 1 point = $rate');
  String get pointsLimitHint => tr3('Не больше остатка баллов и долга по месяцу.',
      'На зиёда аз бақияи холҳо ва қарзи моҳ.', 'Not more than your balance and the month debt.');
  String pointsSpend(int n) => tr3('Списать $n б.', 'Хориҷ $n хол', 'Spend $n pts');
  String get continueAction => tr3('Далее', 'Давом', 'Continue');
  String get summaryMoney => tr3('Деньгами', 'Бо пул', 'Money');
  String get summaryPoints => tr3('Баллами', 'Бо холҳо', 'Points');
  String get summaryTotal => tr3('Итого засчитывается', 'Ҳамагӣ ҳисоб мешавад', 'Total credited');

  // --- Выбор способа ---
  String get methodTitle => tr3('Способ оплаты', 'Тарзи пардохт', 'Payment method');
  String get methodSubtitle => tr3(
      'Платформа деньги не принимает: оплата идёт центру, а приложение фиксирует факт оплаты.',
      'Платформа пул қабул намекунад: пардохт ба марказ меравад, барнома онро сабт мекунад.',
      'The platform does not accept money: you pay the center and the app records it.');
  String get noMethodsEnabled => tr3('Центр пока не включил способы приёма оплаты',
      'Марказ ҳоло тарзҳои пардохтро фаъол накардааст',
      'The center has not enabled any payment method yet');

  // --- Карта ---
  String get cardTitle => tr3('Оплата картой', 'Пардохт бо корт', 'Card payment');
  String get cardNumber => tr3('Номер карты', 'Рақами корт', 'Card number');
  String get cardExpiry => tr3('Срок (ММ/ГГ)', 'Мӯҳлат (ММ/СС)', 'Expiry (MM/YY)');
  String get cardCvc => 'CVC';
  String get cardHolder => tr3('Имя на карте', 'Ном дар корт', 'Name on card');
  String get cardNumberInvalid => tr3('Неверный номер карты', 'Рақами корт нодуруст аст',
      'Invalid card number');
  String get cardExpiryInvalid => tr3('Проверьте срок действия', 'Мӯҳлатро санҷед',
      'Check the expiry date');
  String get cardCvcInvalid => tr3('3 цифры', '3 рақам', '3 digits');
  String get cardHolderInvalid => tr3('Укажите имя', 'Номро нависед', 'Enter the name');
  String get cardNotStored => tr3('Данные карты не сохраняются и нигде не записываются.',
      'Маълумоти корт нигоҳ дошта намешавад.', 'Card data is never stored or logged.');
  String get cardDemoHint => tr3('Демо-карты: 4242 4242 4242 4242 успех, 4000 0000 0000 0002 отказ, 4000 0000 0000 3220 шаг 3-D Secure (код 123456).',
      'Кортҳои намоишӣ: 4242 4242 4242 4242 муваффақ, 4000 0000 0000 0002 рад, 4000 0000 0000 3220 3-D Secure (рамз 123456).',
      'Demo cards: 4242 4242 4242 4242 success, 4000 0000 0000 0002 declined, 4000 0000 0000 3220 3-D Secure step (code 123456).');
  String payAmount(String amount) => tr3('Оплатить $amount', 'Пардохт $amount', 'Pay $amount');
  String get cardDeclined => tr3('Банк отклонил операцию. Попробуйте другую карту.',
      'Бонк амалро рад кард. Кортро иваз кунед.', 'The bank declined the payment. Try another card.');
  String get threeDsTitle => tr3('Подтверждение 3-D Secure', 'Тасдиқи 3-D Secure', '3-D Secure verification');
  String get threeDsHint => tr3('Банк отправил код подтверждения. В демо введите 123456.',
      'Бонк рамзи тасдиқ фиристод. Дар намоиш 123456-ро ворид кунед.',
      'The bank sent a code. In the demo enter 123456.');
  String get threeDsCodeField => tr3('Код из SMS', 'Рамз аз SMS', 'SMS code');
  String get threeDsWrong => tr3('Неверный код 3-D Secure', 'Рамзи 3-D Secure нодуруст аст',
      'Wrong 3-D Secure code');
  String get confirm => tr3('Подтвердить', 'Тасдиқ', 'Confirm');

  // --- Перевод p2p ---
  String get transferTitle => tr3('Перевод сотруднику центра', 'Интиқол ба корманди марказ',
      'Transfer to center staff');
  String get requisites => tr3('Реквизиты', 'Реквизитҳо', 'Requisites');
  String get recipient => tr3('Получатель', 'Гиранда', 'Recipient');
  String get accountOrWallet => tr3('Кошелёк или карта', 'Ҳамён ё корт', 'Wallet or card');
  String get purposeLabel => tr3('Назначение платежа', 'Мақсади пардохт', 'Payment purpose');
  String transferPurpose(String child, String period) => tr3(
      'Оплата обучения: $child, $period',
      'Пардохти таълим: $child, $period',
      'Tuition: $child, $period');
  String get copy => tr3('Копировать', 'Нусхабардорӣ', 'Copy');
  String get copied => tr3('Скопировано', 'Нусха шуд', 'Copied');
  String get txNumber => tr3('Номер транзакции', 'Рақами транзаксия', 'Transaction number');
  String get txNumberInvalid => tr3('Укажите номер транзакции из чека (от 4 символов)',
      'Рақами транзаксияро аз чек нависед (аз 4 аломат)',
      'Enter the transaction number from the receipt (4+ characters)');
  String get txNumberDuplicate => tr3('Этот номер транзакции уже использован в центре. Проверьте номер в чеке.',
      'Ин рақами транзаксия дар марказ истифода шудааст. Рақамро санҷед.',
      'This transaction number is already used in the center. Check the number.');
  String get cardLast4Label => tr3('Последние 4 цифры карты или кошелька',
      '4 рақами охири корт ё ҳамён', 'Last 4 digits of card or wallet');
  String get cardLast4Invalid => tr3('Ровно 4 цифры', 'Дақиқан 4 рақам', 'Exactly 4 digits');
  String get transferDate => tr3('Дата перевода', 'Санаи интиқол', 'Transfer date');
  String get transferDateFuture => tr3('Дата не может быть в будущем',
      'Сана дар оянда буда наметавонад', 'The date cannot be in the future');
  String get screenshotOptional => tr3('Скриншот перевода (необязательно)',
      'Скриншоти интиқол (ихтиёрӣ)', 'Transfer screenshot (optional)');
  String get screenshotAttached => tr3('Скриншот приложен (имитация)',
      'Скриншот замима шуд (тақлид)', 'Screenshot attached (mock)');
  String get attachScreenshot => tr3('Приложить скриншот', 'Замима кардани скриншот', 'Attach screenshot');
  String get sendTransferInfo => tr3('Сообщить о переводе', 'Хабар додан дар бораи интиқол',
      'Report the transfer');

  // --- Наличные ---
  String get cashTitle => tr3('Оплата наличными в кассе', 'Пардохти нақд дар касса',
      'Cash at the desk');
  String get cashCodeLabel => tr3('Код кассира', 'Рамзи кассир', 'Cashier code');
  String get cashCodeHint => tr3('Назовите этот код кассиру и принесите сумму наличными.',
      'Ин рамзро ба кассир гӯед ва маблағро нақд биёред.',
      'Tell this code to the cashier and bring the cash.');
  String get cashDesk => tr3('Касса центра', 'Кассаи марказ', 'Center cash desk');
  String get hoursLabel => tr3('Часы работы', 'Соатҳои корӣ', 'Opening hours');
  String get cashCreateRequest => tr3('Создать заявку на оплату', 'Сохтани дархости пардохт',
      'Create payment request');
  String get cashCreated => tr3('Заявка создана. Платёж ждёт внесения в кассу.',
      'Дархост сохта шуд. Пардохт интизори гузоштан ба касса аст.',
      'Request created. The payment waits for the cash desk.');

  // --- Статус платежа ---
  String get statusScreenTitle => tr3('Статус платежа', 'Ҳолати пардохт', 'Payment status');
  String get paymentCreatedTitle => tr3('Платёж создан', 'Пардохт сохта шуд', 'Payment created');
  String get paymentAcceptedTitle => tr3('Платёж принят', 'Пардохт қабул шуд', 'Payment accepted');
  String get paymentReconciledTitle => tr3('Платёж сверен центром', 'Пардохт аз ҷониби марказ мутобиқ шуд',
      'Payment reconciled by the center');
  String get paymentRejectedTitle => tr3('Платёж отклонён', 'Пардохт рад шуд', 'Payment rejected');
  String get paymentReversedTitle => tr3('Платёж сторнирован', 'Пардохт сторно шуд', 'Payment reversed');
  String get stepCreated => tr3('Создан', 'Сохта шуд', 'Created');
  String get stepCenter => tr3('Центр принял', 'Марказ қабул кард', 'Center accepted');
  String get stepReconciled => tr3('Сверен', 'Мутобиқ шуд', 'Reconciled');
  String get chargeAfter => tr3('Начисление после платежа', 'Ҳисоб пас аз пардохт', 'Charge after payment');
  String get reasonLabel => tr3('Причина', 'Сабаб', 'Reason');
  String get receiptInfo => tr3('Квитанция', 'Квитансия', 'Receipt');
  String get receiptNumberLabel => tr3('Номер', 'Рақам', 'Number');
  String get cashierLabel => tr3('Кассир', 'Кассир', 'Cashier');
  String get shiftLabel => tr3('Смена', 'Баст', 'Shift');
  String get dateTimeLabel => tr3('Дата и время', 'Сана ва вақт', 'Date and time');
  String get amountLabel => tr3('Сумма', 'Маблағ', 'Amount');
  String get openReceipt => tr3('Открыть квитанцию', 'Кушодани квитансия', 'Open receipt');
  String get emulateConfirm => tr3('Эмулировать подтверждение центром', 'Тақлиди тасдиқи марказ',
      'Simulate center confirmation');
  String get emulateConfirmHint => tr3('Демо-режим: заменяет действие кассира и администратора.',
      'Реҷаи намоишӣ: ҷойи амали кассир ва маъмурро мегирад.',
      'Demo mode: stands in for the cashier and admin action.');
  String get done => tr3('Готово', 'Тайёр', 'Done');
  String get refreshStatus => tr3('Обновить статус', 'Навсозии ҳолат', 'Refresh status');
  String get paymentNotFound => tr3('Платёж не найден', 'Пардохт ёфт нашуд', 'Payment not found');

  // --- Квитанция ---
  String get receiptTitle => tr3('Квитанция', 'Квитансия', 'Receipt');
  String get receiptNotFiscal => tr3('Не фискальный документ', 'Ҳуҷҷати фискалӣ нест', 'Not a fiscal document');
  String get receiptCenter => tr3('Центр', 'Марказ', 'Center');
  String get receiptStudent => tr3('Ученик', 'Хонанда', 'Student');
  String get receiptGroup => tr3('Группа', 'Гурӯҳ', 'Group');
  String get receiptMonth => tr3('Месяц', 'Моҳ', 'Month');
  String get receiptMethod => tr3('Способ оплаты', 'Тарзи пардохт', 'Payment method');
  String get receiptStatus => tr3('Статус', 'Ҳолат', 'Status');
  String get receiptDate => tr3('Дата', 'Сана', 'Date');
  String get receiptMoney => tr3('Оплачено деньгами', 'Бо пул пардохт шуд', 'Paid with money');
  String get receiptPoints => tr3('Оплачено баллами', 'Бо холҳо пардохт шуд', 'Paid with points');
  String get receiptTotal => tr3('Итого засчитано', 'Ҳамагӣ ҳисоб шуд', 'Total credited');
  String get receiptReference => tr3('Код проверки', 'Рамзи санҷиш', 'Reference code');
  String get downloadPdf => tr3('Скачать PDF', 'Боргирии PDF', 'Download PDF');
  String get share => tr3('Поделиться', 'Мубодила', 'Share');
  String get receiptCopied => tr3('Квитанция скопирована в буфер обмена', 'Расид нусхабардорӣ шуд',
      'Receipt copied to clipboard');
  String get copyReceipt => tr3('Скопировать квитанцию', 'Нусхабардории расид', 'Copy receipt');
  String get pdfFailed => tr3('Не удалось подготовить PDF', 'PDF омода нашуд', 'Could not prepare the PDF');
  String receiptFileName(String number) => 'receipt-$number.pdf';
  String get receiptOpen => tr3('Открыть', 'Кушодан', 'Open');

  // --- Сверка (администратор центра) ---
  String get reconcileTitle => tr3('Сверка платежей', 'Мутобиқсозии пардохтҳо', 'Payment reconciliation');
  String get reconcileSubtitle => tr3('Принять, сверить, отклонить или сторнировать платежи',
      'Қабул, мутобиқ, рад ё сторно кардани пардохтҳо', 'Accept, reconcile, reject or reverse payments');
  String get filterNeedsAction => tr3('Требуют действия', 'Амал лозим', 'Need action');
  String get filterAll => tr3('Все', 'Ҳама', 'All');
  String get filterReconciled => tr3('Сверены', 'Мутобиқшуда', 'Reconciled');
  String get filterClosed => tr3('Закрытые', 'Баста', 'Closed');
  String get nothingToReconcile => tr3('Платежей, требующих действия, нет', 'Пардохти амалталаб нест',
      'No payments need action');
  String get recordCash => tr3('Внести в кассу', 'Ба касса гузоштан', 'Record at desk');
  String get reconcileAction => tr3('Сверить', 'Мутобиқ кардан', 'Reconcile');
  String get rejectAction => tr3('Отклонить', 'Рад кардан', 'Reject');
  String get reverseAction => tr3('Сторно', 'Сторно', 'Reverse');
  String get reasonRequired => tr3('Укажите причину', 'Сабабро нависед', 'Enter a reason');
  String get rejectDialogTitle => tr3('Отклонить платёж', 'Рад кардани пардохт', 'Reject the payment');
  String get reverseDialogTitle => tr3('Сторно платежа', 'Сторнои пардохт', 'Reverse the payment');
  String get reverseDialogHint => tr3('Долг будет пересчитан, квитанция станет «Сторнирована». Баллы не возвращаются.',
      'Қарз аз нав ҳисоб мешавад, квитансия «Сторно» мегардад. Холҳо баргардонида намешаванд.',
      'The debt is recalculated and the receipt marked Reversed. Points are not refunded.');
  String get cashierField => tr3('Кассир', 'Кассир', 'Cashier');
  String get shiftField => tr3('Смена', 'Баст', 'Shift');
  String get selfReconcileTitle => tr3('Самосверка', 'Худмутобиқсозӣ', 'Self-reconciliation');
  String get selfReconcileBody => tr3('Этот платёж внесли вы. Сверка допускается только с подтверждением, и запись будет помечена «самосверка».',
      'Ин пардохтро шумо ворид кардед. Мутобиқсозӣ танҳо бо тасдиқ ва бо аломати «худмутобиқсозӣ» мумкин аст.',
      'You recorded this payment. Reconciliation needs your confirmation and is marked as self-reconciled.');
  String get selfReconcileCheck => tr3('Я проверил поступление', 'Ман воридшавиро санҷидам',
      'I have verified the receipt of funds');
  String get selfReconciledMark => tr3('самосверка', 'худмутобиқсозӣ', 'self-reconciled');
  String get methodDisabledHint => tr3('Способ отключён в центре', 'Тарз дар марказ хомӯш аст',
      'This method is disabled in the center');
  String get cashCodeShort => tr3('Код', 'Рамз', 'Code');
  String get adminEntryTitle => tr3('Сверка платежей', 'Мутобиқсозии пардохтҳо', 'Payment reconciliation');
  String adminEntrySubtitle(int n) => n == 0
      ? tr3('Платежей, требующих действия, нет', 'Пардохти амалталаб нест', 'Nothing needs action')
      : tr3('Требуют действия: $n', 'Амал лозим: $n', 'Need action: $n');
  String get actionDone => tr3('Готово', 'Иҷро шуд', 'Done');
}
