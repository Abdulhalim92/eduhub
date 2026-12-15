import 'app_strings.dart';
import 'teacher_cabinet_strings.dart';

/// Строки вкладки «Профиль» кабинета преподавателя и раздела «Доходы»:
/// профиль, ведомость за месяц, история выплат, схема выплат, способ
/// получения, центры и роли, уведомления, помощь, выход (RU / TJ / EN).
extension TeacherProfileStrings on AppStrings {
  String _pl(int n, String one, String few, String many, String tg,
      String enOne, String enMany) {
    if (isTg) return tg;
    if (isEn) return n == 1 ? enOne : enMany;
    final a = n.abs() % 10;
    final b = n.abs() % 100;
    if (a == 1 && b != 11) return one;
    if (a >= 2 && a <= 4 && (b < 12 || b > 14)) return few;
    return many;
  }

  String _monthLower(int month) => monthLong(month).toLowerCase();

  // --- Профиль ---
  String get profileEditTooltip =>
      tr3('Редактировать профиль', 'Таҳрири профил', 'Edit profile');
  String statGroupsLabel(int n) =>
      _pl(n, 'группа', 'группы', 'групп', 'гурӯҳ', 'group', 'groups');
  String statStudentsLabel(int n) =>
      _pl(n, 'ученик', 'ученика', 'учеников', 'хонанда', 'student', 'students');
  String get statParentRating =>
      tr3('оценка родителей', 'баҳои падару модарон', 'parent rating');

  String incomeCardTitle(int month) =>
      '${this.incomeTitle} · ${_monthLower(month)}';
  String get incomePaidAtMonthEnd => tr3(
      'Центр выплачивает в конце месяца',
      'Марказ дар охири моҳ пардохт мекунад',
      'The center pays at the end of the month');
  String incomeForecastLine(String forecast, int lessons) => tr3(
      'Прогноз на месяц: $forecast · проведено ${lessonsWord(lessons)}',
      'Пешбинии моҳ: $forecast · гузаронида шуд ${lessonsWord(lessons)}',
      'Month forecast: $forecast · ${lessonsWord(lessons)} held');
  String lessonsWord(int n) => _pl(n, '$n урок', '$n урока', '$n уроков',
      '$n дарс', '$n lesson', '$n lessons');
  String get statementButton => tr3('Ведомость', 'Варақа', 'Statement');

  String get accountSection => tr3('Аккаунт', 'Ҳисоб', 'Account');
  String get centersAndRoles =>
      tr3('Центры и роли', 'Марказҳо ва нақшҳо', 'Centers and roles');
  String centersRolesSub(int centers, int roles) => tr3(
      '$centers ${_pl(centers, 'центр', 'центра', 'центров', '', '', '')} · '
          '$roles ${_pl(roles, 'роль', 'роли', 'ролей', '', '', '')}',
      '$centers марказ · $roles нақш',
      '$centers ${centers == 1 ? 'center' : 'centers'} · '
          '$roles ${roles == 1 ? 'role' : 'roles'}');
  String get invitationsFromCenters => tr3('Приглашения от центров',
      'Даъватҳо аз марказҳо', 'Invitations from centers');
  String get invitationsAwaiting =>
      tr3('Ждут ответа', 'Ҷавобро интизоранд', 'Awaiting your reply');
  String get invitationsNone =>
      tr3('Новых нет', 'Нав нест', 'No new invitations');
  String get notifSettingsRow =>
      tr3('Уведомления', 'Огоҳиномаҳо', 'Notifications');
  String get notifSettingsRowSub => tr3('Урок, чат, проверка работ',
      'Дарс, чат, санҷиши корҳо', 'Lessons, chats, work review');
  String get helpRow => tr3('Помощь', 'Кумак', 'Help');
  String get helpRowSub => tr3('Вопросы и связь с поддержкой',
      'Саволҳо ва алоқа бо дастгирӣ', 'Questions and support');
  String get securitySection =>
      tr3('Безопасность и данные', 'Амният ва маълумот', 'Security and data');

  // --- Выход ---
  String get logoutQuestion => tr3(
      'Выйти из аккаунта?', 'Аз ҳисоб мебароед?', 'Log out of your account?');
  String get logoutBodySaved => tr3(
      'Неотправленные отметки сохранятся на устройстве и уйдут при следующем входе.',
      'Қайдҳои нофиристодашуда дар дастгоҳ нигоҳ дошта мешаванд ва ҳангоми воридшавии оянда фиристода мешаванд.',
      'Unsent marks stay on the device and are sent the next time you sign in.');
  String logoutPendingNote(int n) => tr3(
      'Сейчас не отправлено: $n. Они сохранятся на устройстве.',
      'Ҳоло фиристода нашудааст: $n. Онҳо дар дастгоҳ нигоҳ дошта мешаванд.',
      'Not sent yet: $n. They will be kept on the device.');
  String get logoutStay => tr3('Остаться', 'Мондан', 'Stay');
  String get logoutConfirm => tr3('Выйти', 'Баромадан', 'Log out');

  // --- Ведомость («Доходы») ---
  String incomeHeaderSub(int month, int year) => tr3(
      '${monthLong(month)} $year · ведомость',
      '${monthLong(month)} $year · варақа',
      '${monthLong(month)} $year · statement');
  String statementHeaderTitle(int month, int year) => tr3(
      'Ведомость · ${_monthLower(month)} $year',
      'Варақа · ${_monthLower(month)} $year',
      'Statement · ${_monthLower(month)} $year');
  String get statementArchiveTitle => tr3('Ведомость', 'Варақа', 'Statement');
  String statementArchiveSub(int month, int year) => tr3(
      '${monthLong(month)} $year',
      '${monthLong(month)} $year',
      '${monthLong(month)} $year');
  String get payableLabel => tr3('к выплате', 'барои пардохт', 'to be paid');
  String payableBreakdown({
    required String accrued,
    required int bonus,
    required int advance,
    required int penalty,
    required String Function(int) money,
  }) {
    final parts = <String>[
      '${tr3('начислено', 'ҳисоб шуд', 'accrued')} $accrued',
      if (bonus > 0) '${tr3('премии', 'мукофотҳо', 'bonuses')} ${money(bonus)}',
      if (advance > 0)
        '${tr3('аванс', 'пеш аз мӯҳлат', 'advance')} −${money(advance)}',
      if (penalty > 0)
        '${tr3('штрафы', 'ҷаримаҳо', 'penalties')} −${money(penalty)}',
    ];
    return '$payableLabel · ${parts.join(', ')}';
  }

  String get statusAwaiting =>
      tr3('Ожидает выплаты', 'Интизори пардохт', 'Awaiting payout');
  String get statusPartial =>
      tr3('Выплачено частично', 'Қисман пардохт шуд', 'Partially paid');
  String get statusPaid => tr3('Выплачено', 'Пардохт шуд', 'Paid');
  String get statusNoAccruals =>
      tr3('Начислений нет', 'Ҳисобкунӣ нест', 'No accruals');
  String get statusAwaitingHint => tr3(
      'Центр выплачивает зарплату в конце месяца. Ведомость закрывает центр.',
      'Марказ маошро дар охири моҳ медиҳад. Варақаро марказ мебандад.',
      'The center pays the salary at the end of the month. The center closes the statement.');
  String statusPartialHint(String paid, String left) => tr3(
      'Выплачено $paid, осталось $left.',
      'Пардохт шуд $paid, боқӣ монд $left.',
      'Paid $paid, $left left.');
  String statusPaidHint(String date) => tr3('Центр выплатил $date.',
      'Марказ $date пардохт кард.', 'Paid by the center on $date.');
  String get statusNoAccrualsHint => tr3(
      'За этот месяц нет проведённых занятий и записей центра.',
      'Барои ин моҳ дарси гузаронидашуда ва қайди марказ нест.',
      'No held lessons or center records for this month.');

  String get statusOverdrawn => tr3('Удержано больше начисленного',
      'Нигоҳдошт аз ҳисобшуда зиёд аст', 'Deductions exceed accruals');
  String statusOverdrawnHint(String debt) => tr3(
      'К выплате 0. Остаток долга перед центром: $debt.',
      'Барои пардохт 0. Қарзи боқимонда ба марказ: $debt.',
      'Nothing to pay. Remaining debt to the center: $debt.');
  String get statusSettled =>
      tr3('Выплачивать нечего', 'Пардохт кардан лозим нест', 'Nothing to pay');
  String get statusSettledHint => tr3(
      'Начисления и удержания сошлись в ноль.',
      'Ҳисобшуда ва нигоҳдошт баробар шуданд.',
      'Accruals and deductions cancel out.');
  String overdrawnNote(String over, String debt) => tr3(
      'Удержано больше начисленного: $over. Остаток долга: $debt.',
      'Нигоҳдошт аз ҳисобшуда зиёд: $over. Қарзи боқимонда: $debt.',
      'Deductions exceed accruals: $over. Remaining debt: $debt.');
  String get overdrawnRow => tr3('Удержано больше начисленного',
      'Нигоҳдошт аз ҳисобшуда зиёд', 'Deductions exceed accruals');
  String statementPayableTitle(int month) => tr3(
      'К выплате за ${_monthLower(month)}',
      'Барои пардохт ${_monthLower(month)}',
      'To pay for ${monthLong(month)}');

  String get accruedBySchemes =>
      tr3('Начислено по схемам', 'Ҳисоб аз рӯи нақшаҳо', 'Accrued by schemes');
  String schemeTitle(String type) => switch (type) {
        'fixed' => tr3('Фиксированная ставка', 'Меъёри собит', 'Fixed rate'),
        'perhead' =>
          tr3('Подушевая оплата', 'Пардохти сарона', 'Per-student pay'),
        'revshare' => tr3('Процент от оплат группы', 'Фоиз аз пардохтҳои гурӯҳ',
            'Share of group payments'),
        _ => type,
      };
  String calcFixed(int lessons, String unit) => tr3(
      '${_pl(lessons, '$lessons урок', '$lessons урока', '$lessons уроков', '', '', '')} × $unit',
      '$lessons дарс × $unit',
      '$lessons ${lessons == 1 ? 'lesson' : 'lessons'} × $unit');
  String calcVisits(int visits, String unit) => tr3(
      '${_pl(visits, '$visits посещение', '$visits посещения', '$visits посещений', '', '', '')} × $unit',
      '$visits ҳузур × $unit',
      '$visits ${visits == 1 ? 'visit' : 'visits'} × $unit');
  String calcLessonsOnly(int lessons) => lessonsWord(lessons);
  String calcRevShare(int percent, int lessons) =>
      '$percent% · ${lessonsWord(lessons)}';
  String inclSubstitutions(int n) => tr3(
      'в т.ч. ${_pl(n, '$n замена', '$n замены', '$n замен', '', '', '')}',
      'аз он ҷумла $n ивазкунӣ',
      'incl. $n ${n == 1 ? 'substitution' : 'substitutions'}');
  String get noAccrualsTitle =>
      tr3('Начислений пока нет', 'Ҳисобкунӣ ҳоло нест', 'No accruals yet');
  String get noAccrualsHint => tr3(
      'Начисление идёт только за занятия со статусом «Проведён».',
      'Ҳисобкунӣ танҳо барои дарсҳои дорои ҳолати «Гузаронида шуд» меравад.',
      'Accruals are made only for lessons with the status “Held”.');

  String get manualRecords =>
      tr3('Ручные записи центра', 'Қайдҳои дастии марказ', 'Center records');
  String get withReason => tr3('с причиной', 'бо сабаб', 'with a reason');
  String adjustmentTitle(String kind) => switch (kind) {
        'bonus' => tr3('Премия', 'Мукофот', 'Bonus'),
        'advance' => tr3('Аванс', 'Пешпардохт', 'Advance'),
        _ => tr3('Штраф', 'Ҷарима', 'Penalty'),
      };
  String get noPenaltiesTitle =>
      tr3('Штрафов нет', 'Ҷарима нест', 'No penalties');
  String noPenaltiesSub(int month) => tr3(
      'В ${_monthLowerPrep(month)} штрафов не вносили',
      'Дар ${_monthLower(month)} ҷарима дохил карда нашуд',
      'No penalties were entered in ${monthLong(month)}');
  String _monthLowerPrep(int month) {
    const prep = [
      'январе',
      'феврале',
      'марте',
      'апреле',
      'мае',
      'июне',
      'июле',
      'августе',
      'сентябре',
      'октябре',
      'ноябре',
      'декабре',
    ];
    return (!isTg && !isEn)
        ? prep[(month - 1).clamp(0, 11)]
        : _monthLower(month);
  }

  String get noManualRecordsTitle =>
      tr3('Записей центра нет', 'Қайди марказ нест', 'No center records');
  String get noManualRecordsSub => tr3(
      'Премии, авансы и штрафы вносит центр с указанием причины.',
      'Мукофот, пешпардохт ва ҷаримаро марказ бо сабаб дохил мекунад.',
      'The center enters bonuses, advances and penalties with a reason.');
  String get adjustmentsUnavailable => tr3(
      'Записи центра недоступны в режиме API: сервер их пока не отдаёт.',
      'Қайдҳои марказ дар ҳолати API дастнорас: сервер ҳоло намедиҳад.',
      'Center records are not available in API mode: the server does not provide them yet.');

  String statementTotalTitle(int month) => tr3('Итог за ${_monthLower(month)}',
      'Ҷамъи ${_monthLower(month)}', 'Total for ${monthLong(month)}');
  String get totalAccrued => accruedBySchemes;
  String get totalBonuses => tr3('Премии', 'Мукофотҳо', 'Bonuses');
  String get totalAdvance => tr3('Аванс', 'Пешпардохт', 'Advance');
  String get totalPenalties => tr3('Штрафы', 'Ҷаримаҳо', 'Penalties');
  String get totalPaid => tr3('Выплачено', 'Пардохт шуд', 'Paid');
  String get totalToPay =>
      tr3('Осталось выплатить', 'Боқимонда барои пардохт', 'Left to pay');
  String get schemeButton => salaryAgreementsTitle;
  String get payoutMethodButton =>
      tr3('Способ получения', 'Тарзи гирифтан', 'Payout method');
  String get accrualsByLessonButton => tr3(
      'Начисления по урокам', 'Ҳисобкунӣ аз рӯи дарсҳо', 'Accruals by lesson');
  String get statementFootnote => tr3(
      'Начисление идёт только за занятия со статусом «Проведён». Если урок провёл заменяющий преподаватель, оплата идёт по его схеме, а занятие исключается из вашей ведомости.',
      'Ҳисобкунӣ танҳо барои дарсҳои «Гузаронида шуд» меравад. Агар дарсро ивазкунанда гузаронад, пардохт аз рӯи нақшаи ӯст ва дарс аз варақаи шумо хориҷ мешавад.',
      'Accruals are made only for lessons with the status “Held”. If a substitute taught the lesson, pay follows the substitute’s scheme and the lesson is excluded from your statement.');
  String get demoPayoutButton => tr3('Имитировать выплату центром',
      'Имитацияи пардохти марказ', 'Simulate center payout');
  String get demoPayoutDone => tr3('Выплата проведена (демо)',
      'Пардохт анҷом ёфт (намоишӣ)', 'Payout completed (demo)');
  String get paidOn => tr3('Выплачено', 'Пардохт шуд', 'Paid');
  String get payoutDetailLabel =>
      tr3('Состав выплаты', 'Таркиби пардохт', 'Payout breakdown');
  String paidHero(String date) =>
      tr3('Выплачено $date', 'Пардохт шуд $date', 'Paid on $date');

  // --- История выплат ---
  String get centerPayouts =>
      tr3('Выплаты центра', 'Пардохтҳои марказ', 'Center payouts');
  String payoutRowTitle(int month) => tr3('Зарплата за ${_monthLower(month)}',
      'Маош барои ${_monthLower(month)}', 'Salary for ${monthLong(month)}');
  String get payoutPaidPill => tr3('выплачено', 'пардохт шуд', 'paid');
  String payoutToCard(String mask) =>
      tr3('на карту $mask', 'ба корт $mask', 'to card $mask');
  String get payoutCashAtCenter =>
      tr3('наличными в центре', 'нақд дар марказ', 'cash at the center');
  String payoutBank(String mask) => mask.isEmpty
      ? tr3('банковским переводом', 'бо интиқоли бонкӣ', 'by bank transfer')
      : tr3('банковским переводом $mask', 'бо интиқоли бонкӣ $mask',
          'by bank transfer $mask');
  String get payoutsEmptyTitle =>
      tr3('Выплат пока не было', 'Пардохтҳо ҳоло набуданд', 'No payouts yet');
  String get payoutsEmptyHint => tr3(
      'Центр выплачивает зарплату в конце месяца: выплата появится здесь.',
      'Марказ маошро дар охири моҳ медиҳад: пардохт дар ин ҷо пайдо мешавад.',
      'The center pays the salary at the end of the month: the payout will appear here.');
  String get payoutsUnavailable => tr3(
      'История выплат недоступна в режиме API: сервер её пока не отдаёт.',
      'Таърихи пардохтҳо дар ҳолати API дастнорас: сервер ҳоло намедиҳад.',
      'Payout history is not available in API mode: the server does not provide it yet.');
  String get payoutsFootnote => tr3(
      'Центр выплачивает зарплату в конце месяца. В каждой выплате видны начисления по схемам, премии, авансы и штрафы с причинами.',
      'Марказ маошро дар охири моҳ медиҳад. Дар ҳар пардохт ҳисобкунӣ аз рӯи нақшаҳо, мукофот, пешпардохт ва ҷаримаҳо бо сабабҳо намоён аст.',
      'The center pays the salary at the end of the month. Each payout shows accruals by scheme, bonuses, advances and penalties with reasons.');
  String get statementImmutable => tr3(
      'Записи нельзя удалить или изменить: отмена возможна только сторно с причиной.',
      'Қайдҳоро нест ё тағйир кардан мумкин нест: бекор кардан танҳо бо сторно ва сабаб мумкин аст.',
      'Records cannot be deleted or edited: reversal is possible only by a storno with a reason.');
  String get payoutMethodsLink => tr3(
      'Способ получения выплат', 'Тарзи гирифтани пардохтҳо', 'Payout method');

  // --- Схема выплат ---
  String get schemeViewOnlyNote => tr3(
      'Схему задаёт администратор центра: для вас по умолчанию или для отдельной группы. Схема группы важнее. Здесь она только для просмотра.',
      'Нақшаро маъмури марказ таъин мекунад: барои шумо ба таври пешфарз ё барои гурӯҳи алоҳида. Нақшаи гурӯҳ муҳимтар аст. Дар ин ҷо танҳо барои дидан.',
      'The center administrator sets the scheme: by default for you or for a single group. The group scheme takes precedence. Here it is view-only.');
  String get schemeActive => tr3('Действует', 'Амал мекунад', 'Active');
  String schemeFixedRule(String amount) => tr3(
      '$amount за проведённое занятие, число учеников не важно',
      '$amount барои дарси гузаронидашуда, шумораи хонандагон муҳим нест',
      '$amount per held lesson, number of students does not matter');
  String schemePerHeadRule(String amount) => tr3(
      '$amount за присутствовавшего и опоздавшего; за пропуск начисления нет',
      '$amount барои ҳозиршуда ва дерomадa; барои ғоибӣ ҳисобкунӣ нест',
      '$amount per present or late student; nothing for an absence');
  String schemeRevShareRule(int percent, String price) => price.isEmpty
      ? tr3(
          '$percent% от базового прайса урока по присутствовавшим, без учёта скидок',
          '$percent% аз нархи асосии дарс аз рӯи ҳозиршудагон, бе назардошти тахфифҳо',
          '$percent% of the base lesson price for present students, discounts not applied')
      : tr3(
          '$percent% от прайса урока $price по присутствовавшим, без учёта скидок',
          '$percent% аз нархи дарс $price аз рӯи ҳозиршудагон, бе назардошти тахфифҳо',
          '$percent% of the lesson price $price for present students, discounts not applied');
  String schemeScopeBranch(String branch) =>
      tr3('Филиал · $branch', 'Филиал · $branch', 'Branch · $branch');
  String schemeScopeCourse(String course) =>
      tr3('Курс · $course', 'Курс · $course', 'Course · $course');
  String get writeToAdmin => tr3('Написать администратору', 'Ба маъмур нависед',
      'Message the administrator');

  // --- Способ получения ---
  String get payoutMethodSub => tr3('Выплата в конце месяца',
      'Пардохт дар охири моҳ', 'Paid at the end of the month');
  String get payoutMethodLead => tr3(
      'Как центр выплачивает вам зарплату в конце месяца.',
      'Марказ маошро дар охири моҳ чӣ тавр медиҳад.',
      'How the center pays your salary at the end of the month.');
  String get payoutCashSub => tr3('Получаю у кассира',
      'Назди хазинадор мегирам', 'I collect it from the cashier');
  String get payoutBankSub => tr3(
      'Счёт указывается при выплате',
      'Ҳисоб ҳангоми пардохт нишон дода мешавад',
      'The account is given at payout');
  String get payoutCardSubEmpty => tr3(
      'Укажите номер карты', 'Рақами кортро нависед', 'Enter the card number');
  String get cardNumberLabel =>
      tr3('Номер карты', 'Рақами корт', 'Card number');
  String get accountNumberLabel =>
      tr3('Номер счёта', 'Рақами ҳисоб', 'Account number');
  String get payoutMaskNote => tr3(
      'Номер карты в системе хранится только в виде маски. Способ и реквизиты — допущение в спецификации (Q-044), порядок ввода уточняется.',
      'Рақами корт дар низом танҳо дар шакли ниқоб нигоҳ дошта мешавад. Тарз ва реквизитҳо — фарзия дар мушаххасот (Q-044), тартиби ворид кардан возеҳ карда мешавад.',
      'The card number is stored only as a mask. The method and details are an assumption in the specification (Q-044); the entry procedure is being clarified.');
  String get payoutCardInvalid => tr3(
      'Введите номер карты (не менее 12 цифр)',
      'Рақами кортро ворид кунед (на камтар аз 12 рақам)',
      'Enter the card number (at least 12 digits)');
  String get payoutAccountInvalid => tr3(
      'Введите номер счёта (не менее 6 цифр)',
      'Рақами ҳисобро ворид кунед (на камтар аз 6 рақам)',
      'Enter the account number (at least 6 digits)');
  String get payoutMethodSaved => tr3('Способ получения сохранён',
      'Тарзи гирифтан нигоҳ дошта шуд', 'Payout method saved');

  // --- Центры и роли ---
  String myCentersCount(int n) =>
      tr3('Мои центры · $n', 'Марказҳои ман · $n', 'My centers · $n');
  String get switchRoleNote => tr3(
      'Если у человека несколько ролей в центре, права складываются; рабочую роль выбирают после входа.',
      'Агар шахс дар марказ якчанд нақш дошта бошад, ҳуқуқҳо ҷамъ мешаванд; нақши корӣ баъди воридшавӣ интихоб мешавад.',
      'If a person has several roles in a center, the permissions add up; the working role is chosen after sign-in.');
  String get switchWorkRole => tr3(
      'Сменить рабочую роль', 'Иваз кардани нақши корӣ', 'Switch working role');
  String get centerActivePill => tr3('Активный', 'Фаъол', 'Active');

  // --- Приглашения (оформление) ---
  String get invitationsRightsNote => tr3(
      'Права роли начинают действовать после того, как вы примете приглашение.',
      'Ҳуқуқҳои нақш баъди қабули даъват амал мекунанд.',
      'Role permissions take effect once you accept the invitation.');

  // --- Настройки уведомлений ---
  String get notifSettingsTitle => tr3('Настройки уведомлений',
      'Танзимоти огоҳиномаҳо', 'Notification settings');
  String notifTopicTitle(String key) => switch (key) {
        'lesson_start' => tr3('Начало урока', 'Оғози дарс', 'Lesson start'),
        'unmarked_lesson' =>
          tr3('Неотмеченный урок', 'Дарси қайднашуда', 'Unmarked lesson'),
        'parent_messages' => tr3('Сообщения от родителей',
            'Паёмҳо аз падару модарон', 'Messages from parents'),
        'review_work' =>
          tr3('Работы на проверке', 'Корҳо барои санҷиш', 'Work to review'),
        'payroll' => tr3('Ведомость', 'Варақа', 'Statement'),
        _ => tr3('Приглашения от центров', 'Даъватҳо аз марказҳо',
            'Invitations from centers'),
      };
  String notifTopicSub(String key) => switch (key) {
        'lesson_start' => tr3('Напоминание за 15 минут', 'Ёдрас 15 дақиқа пеш',
            'Reminder 15 minutes before'),
        'unmarked_lesson' => tr3('Если посещаемость не заполнена',
            'Агар ҳозирӣ пур нашуда бошад', 'If attendance is not filled in'),
        'parent_messages' => tr3('Новые сообщения в чатах',
            'Паёмҳои нав дар чатҳо', 'New messages in chats'),
        'review_work' => tr3('Когда ученик сдал ДЗ',
            'Вақте хонанда вазифа супорид', 'When a student submits homework'),
        'payroll' => tr3(
            'Когда центр выплатил или внёс запись',
            'Вақте марказ пардохт кард ё қайд дохил намуд',
            'When the center pays or adds a record'),
        _ => tr3('Новые приглашения', 'Даъватҳои нав', 'New invitations'),
      };
  String get notifSettingsLocalNote => tr3(
      'Настройки хранятся на устройстве.',
      'Танзимот дар дастгоҳ нигоҳ дошта мешавад.',
      'Settings are stored on the device.');
  String get notifSettingsSaved =>
      tr3('Настройки сохранены', 'Танзимот нигоҳ дошта шуд', 'Settings saved');

  // --- Помощь ---
  String get helpTitle => tr3('Помощь', 'Кумак', 'Help');
  String helpQuestion(int i) => switch (i) {
        0 => tr3('Как отметить посещаемость', 'Ҳозириро чӣ тавр қайд кунам',
            'How to mark attendance'),
        1 => tr3(
            'Что делать, если забыл «Начать урок»',
            'Агар «Оғози дарс»-ро фаромӯш кунам',
            'What if I forgot “Start lesson”'),
        _ => tr3('Как работает схема выплат',
            'Нақшаи пардохт чӣ тавр кор мекунад', 'How the pay scheme works'),
      };
  String helpAnswer(int i) => switch (i) {
        0 => tr3(
            'Начать урок → отметить исключения → закончить. Все ученики по умолчанию «Присутствовал».',
            'Оғози дарс → истисноҳоро қайд кунед → анҷом диҳед. Ҳамаи хонандагон ба таври пешфарз «Ҳозир» мебошанд.',
            'Start the lesson → mark the exceptions → finish. All students are “Present” by default.'),
        1 => tr3(
            'Обратитесь к администратору центра: он откроет занятие или внесёт отметки.',
            'Ба маъмури марказ муроҷиат кунед: ӯ дарсро мекушояд ё қайдҳоро дохил мекунад.',
            'Contact the center administrator: they will open the lesson or enter the marks.'),
        _ => tr3(
            'Три схемы: фиксированная ставка за урок, подушевая оплата и процент от оплат группы. Центр выплачивает в конце месяца.',
            'Се нақша: меъёри собит барои дарс, пардохти сарона ва фоиз аз пардохтҳои гурӯҳ. Марказ дар охири моҳ медиҳад.',
            'Three schemes: a fixed rate per lesson, per-student pay and a share of group payments. The center pays at the end of the month.'),
      };
  String get helpWriteAdmin => tr3('Ответ в чате приложения',
      'Ҷавоб дар чати барнома', 'Answer in the app chat');
}
