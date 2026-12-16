import '../core/money/dirams.dart';
import '../core/salary/income_chart_data.dart';
import '../core/salary/income_filter.dart';
import 'app_strings.dart';

/// Строки вкладки «Доходы»: фильтры, диаграммы и история выплат с разбивкой по
/// схемам (RU / TJ / EN). Вынесены в отдельный файл, чтобы не раздувать общий
/// словарь. Таджикские тексты нужно показать носителю.
extension TeacherIncomeStrings on AppStrings {
  String _money(int dirams) =>
      Dirams.format(dirams, currencyLabel: somoniShort);

  // --- Фильтры ---
  String get incomeFilterPeriodTitle => tr3('Период', 'Давра', 'Period');
  String get incomeFilterCenterTitle => tr3('Центр', 'Марказ', 'Center');
  String get incomeFilterGroupTitle => tr3('Группа', 'Гурӯҳ', 'Group');
  String get incomeFilterSchemeTitle => tr3('Схема', 'Нақша', 'Scheme');

  String incomePeriodKindName(IncomePeriodKind k) => switch (k) {
        IncomePeriodKind.month => tr3('Месяц', 'Моҳ', 'Month'),
        IncomePeriodKind.quarter => tr3('Квартал', 'Семоҳа', 'Quarter'),
        IncomePeriodKind.year => tr3('Год', 'Сол', 'Year'),
        IncomePeriodKind.range => tr3('Диапазон', 'Фосила', 'Range'),
      };

  String get allCentersLabel =>
      tr3('Все центры', 'Ҳамаи марказҳо', 'All centers');
  String get allGroupsLabel => tr3('Все группы', 'Ҳамаи гурӯҳҳо', 'All groups');
  String get allSchemesLabel =>
      tr3('Все схемы', 'Ҳамаи нақшаҳо', 'All schemes');

  /// Короткое название схемы для чипа и выбора.
  String incomeSchemeFilterName(IncomeScheme s) => switch (s) {
        IncomeScheme.fixed => tr3('Фиксированная', 'Собит', 'Fixed'),
        IncomeScheme.perhead => tr3('Подушевая', 'Сарона', 'Per student'),
        IncomeScheme.revshare => tr3('Процент', 'Фоиз', 'Percentage'),
        IncomeScheme.substitution =>
          tr3('Замены', 'Ивазкуниҳо', 'Substitutions'),
        IncomeScheme.other => tr3('Прочее', 'Дигар', 'Other'),
      };

  String get incomeFiltersTitle => tr3('Фильтры', 'Филтрҳо', 'Filters');
  String incomeFiltersActive(int n) =>
      tr3('активно $n', 'фаъол: $n', '$n active');
  String get incomeResetShort => tr3('Сбросить', 'Тоза кардан', 'Reset');
  String get incomeResetFilters =>
      tr3('Сбросить фильтры', 'Бекор кардани филтрҳо', 'Reset filters');
  String get incomeApply => tr3('Применить', 'Татбиқ кардан', 'Apply');
  String get incomePickDates =>
      tr3('Выбрать даты', 'Интихоби санаҳо', 'Pick dates');
  String get incomePrevPeriod =>
      tr3('Предыдущий период', 'Давраи қаблӣ', 'Previous period');
  String get incomeNextPeriod =>
      tr3('Следующий период', 'Давраи оянда', 'Next period');
  String get incomeRangeLimitNote => tr3(
      'Диапазон длиннее 24 месяцев сокращается до последних 24.',
      'Фосилаи аз 24 моҳ дароз то 24 моҳи охирин кӯтоҳ карда мешавад.',
      'A range longer than 24 months is shortened to the last 24.');
  String get incomeGroupsUnavailable =>
      tr3('Групп пока нет', 'Гурӯҳҳо ҳоло нестанд', 'No groups yet');

  static const _roman = ['I', 'II', 'III', 'IV'];

  /// Подпись периода на чипе: «Декабрь 2026», «IV кв. 2026», «2026», «01.12.2026 – 15.12.2026».
  String incomePeriodLabel(IncomePeriod p) => switch (p.kind) {
        IncomePeriodKind.month => '${monthLong(p.start.month)} ${p.start.year}',
        IncomePeriodKind.quarter => tr3(
            '${_roman[p.quarterNumber - 1]} кв. ${p.start.year}',
            'Семоҳаи ${_roman[p.quarterNumber - 1]} ${p.start.year}',
            'Q${p.quarterNumber} ${p.start.year}'),
        IncomePeriodKind.year => '${p.start.year}',
        IncomePeriodKind.range =>
          '${formatDate(p.start)} – ${formatDate(p.end)}',
      };

  // --- Итоги ---
  String get incomePeriodTotals =>
      tr3('Итоги за период', 'Натиҷаҳои давра', 'Period totals');
  String get incomeAccruedForPeriod => tr3(
      'Начислено за период', 'Ҳисобшуда барои давра', 'Accrued for the period');
  String get incomePeriodTotalRow =>
      tr3('Итого за период', 'Ҷамъи давра', 'Total for the period');
  String get incomeAccrualOnlyNote => tr3(
      'Группа и схема влияют только на начисления. Премии, аванс, штрафы и итог к выплате показываются без этих фильтров.',
      'Гурӯҳ ва нақша танҳо ба ҳисобкуниҳо таъсир мекунанд. Мукофот, пешпардохт, ҷарима ва маблағи пардохт бе ин филтрҳо нишон дода мешаванд.',
      'Group and scheme affect accruals only. Bonuses, advances, penalties and the total to pay are shown without these filters.');
  String get incomeAccrualOnlyTitle => tr3(
      'Группа и схема влияют только на начисления',
      'Гурӯҳ ва нақша танҳо ба ҳисобкуниҳо таъсир мекунанд',
      'Group and scheme affect accruals only');
  String incomeLessonsInPeriod(int n) =>
      tr3('$n занятий', '$n дарс', '$n ${n == 1 ? 'lesson' : 'lessons'}');
  String get incomePeriodRecordsTitle =>
      tr3('Ручные записи центров', 'Қайдҳои дастии марказҳо', 'Center records');

  // --- Аналитика ---
  String get incomeAnalyticsTitle => tr3('Аналитика', 'Таҳлил', 'Analytics');
  String get incomeNoAccrualsForPeriod => tr3(
      'Пока нет начислений за выбранный период',
      'Барои давраи интихобшуда ҳоло ҳисобкунӣ нест',
      'No accruals for the selected period yet');
  String get incomeDonutTitle => tr3('Из чего складывается доход',
      'Даромад аз чӣ иборат аст', 'What your income is made of');
  String get incomeByGroupsTitle =>
      tr3('По группам', 'Аз рӯи гурӯҳҳо', 'By group');
  String get incomeByCentersTitle =>
      tr3('По центрам', 'Аз рӯи марказҳо', 'By center');
  String get incomeByMonthsTitle =>
      tr3('По месяцам', 'Аз рӯи моҳҳо', 'By month');
  String get incomeOthersLabel => tr3('Остальные', 'Боқимонда', 'Others');
  String get incomeDonutCenterCaption =>
      tr3('начислено', 'ҳисобшуда', 'accrued');

  String incomeSliceName(IncomeSliceKind k) => switch (k) {
        IncomeSliceKind.fixed =>
          tr3('Фиксированная ставка', 'Меъёри собит', 'Fixed rate'),
        IncomeSliceKind.perhead =>
          tr3('Подушевая оплата', 'Пардохти сарона', 'Per-student pay'),
        IncomeSliceKind.revshare =>
          tr3('Процент от оплат', 'Фоиз аз пардохтҳо', 'Share of payments'),
        IncomeSliceKind.substitution =>
          tr3('Замены', 'Ивазкуниҳо', 'Substitutions'),
        IncomeSliceKind.other => tr3('Прочее', 'Дигар', 'Other'),
        IncomeSliceKind.bonus => tr3('Премии', 'Мукофотҳо', 'Bonuses'),
      };

  /// «Фиксированная ставка: 1 200 с., 42%» — для чтения с экрана.
  String incomeSegmentSemantics(String name, int dirams, int percent) =>
      '$name: ${_money(dirams)}, $percent%';

  /// Удержания под кольцом: аванс и штрафы не сегменты диаграммы.
  String incomeDeductionsCaption(int advance, int penalty) => tr3(
      'Удержано: аванс ${_money(advance)}, штрафы ${_money(penalty)}',
      'Нигоҳдошт: пешпардохт ${_money(advance)}, ҷарима ${_money(penalty)}',
      'Withheld: advance ${_money(advance)}, penalties ${_money(penalty)}');

  String get incomeMonthInProgress =>
      tr3('идёт месяц', 'моҳ идома дорад', 'month in progress');

  /// «Декабрь 2026, идёт месяц: 145 с.»: подпись столбца и текст для чтения
  /// с экрана; у неполного месяца добавляется «идёт месяц».
  String incomeMonthBarSemantics(int year, int month, int dirams,
          {bool inProgress = false}) =>
      '${monthLong(month)} $year${inProgress ? ', $incomeMonthInProgress' : ''}: ${_money(dirams)}';

  // --- История выплат ---
  String get historyAccruedLabel => tr3('Начислено', 'Ҳисобшуда', 'Accrued');
  String get historyPayableLabel => tr3('К выплате', 'Барои пардохт', 'To pay');
  String get historyPaidLabel => tr3('Выплачено', 'Пардохт шуд', 'Paid');
  String get historySchemeNote => tr3(
      'Фильтр по схеме относится к начислениям; выплата за месяц — одна сумма.',
      'Филтри нақша ба ҳисобкуниҳо тааллуқ дорад; пардохти моҳ — як маблағ аст.',
      'The scheme filter applies to accruals; the payout for a month is a single amount.');
  String get historyPaidWholeMonth => tr3('сумма за весь месяц',
      'маблағ барои тамоми моҳ', 'amount for the whole month');
  String historyAccruedByScheme(String scheme) => tr3(
      'Начислено по схеме «$scheme»',
      'Ҳисобшуда аз рӯи нақшаи «$scheme»',
      'Accrued by scheme “$scheme”');
  String get historyStatusAwaiting => tr3('Ожидает', 'Интизор', 'Pending');
  String get historyStatusPartial => tr3('Частично', 'Қисман', 'Partial');
  String get historyStatusPaid => tr3('Выплачено', 'Пардохт шуд', 'Paid');
  String get historyNotPaidYet => tr3('Выплата ещё не проведена',
      'Пардохт ҳоло анҷом наёфтааст', 'Not paid yet');
  String get historyBreakdownTitle => tr3(
      'Разбивка по схемам', 'Тақсимот аз рӯи нақшаҳо', 'Breakdown by scheme');
  String get historyTotalToPay =>
      tr3('Итого к выплате', 'Ҷамъ барои пардохт', 'Total to pay');
  String get historyOpenStatement => tr3('Открыть ведомость месяца',
      'Кушодани варақаи моҳ', 'Open the month statement');
  String get historyExpand =>
      tr3('Показать разбивку', 'Нишон додани тақсимот', 'Show breakdown');
  String get historyCollapse =>
      tr3('Скрыть разбивку', 'Пинҳон кардани тақсимот', 'Hide breakdown');
  String get historyUnavailableHint => tr3(
      'Выплаты центра недоступны в режиме API: показаны только начисления.',
      'Пардохтҳои марказ дар ҳолати API дастнорасанд: танҳо ҳисобкуниҳо нишон дода шудаанд.',
      'Center payouts are not available in API mode: only accruals are shown.');
  String historyRowSemantics(String month, String accrued, String status) =>
      '$month: $accrued, $status';
}
