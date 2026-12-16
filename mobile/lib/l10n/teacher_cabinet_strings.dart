import 'app_strings.dart';

/// Строки обновлённого кабинета преподавателя: «Мой день», чаты, журнал урока,
/// комментарий к ученику, итоги урока (RU / TJ / EN). Расширение [AppStrings]
/// вынесено в отдельный файл, чтобы не раздувать общий словарь (как `PaymentStrings`).
extension TeacherCabinetStrings on AppStrings {
  // --- Нижнее меню и общие ---
  String get tabMyDay => tr3('Мой день', 'Рӯзи ман', 'My day');
  String get incomeTitle => tr3('Доходы', 'Даромад', 'Income');
  String get incomeSubtitle => tr3(
      'Начисления, выплаты и схема расчёта',
      'Ҳисобкунӣ, пардохтҳо ва схемаи ҳисоб',
      'Accruals, payouts and pay scheme');

  String weekdayShort(int weekday) {
    final ru = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    final tg = ['Дш', 'Сш', 'Чш', 'Пш', 'Ҷм', 'Шб', 'Яш'];
    final en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final i = (weekday - 1).clamp(0, 6);
    return tr3(ru[i], tg[i], en[i]);
  }

  String get yesterday => tr3('Вчера', 'Дирӯз', 'Yesterday');
  String get tomorrow => tr3('Завтра', 'Фардо', 'Tomorrow');

  /// Склонение числительных для русского; для tg/en — одна форма.
  String _plural(int n, String one, String few, String many, String tg,
      String enOne, String enMany) {
    if (isTg) return tg;
    if (isEn) return n == 1 ? enOne : enMany;
    final a = n.abs() % 10;
    final b = n.abs() % 100;
    if (a == 1 && b != 11) return one;
    if (a >= 2 && a <= 4 && (b < 12 || b > 14)) return few;
    return many;
  }

  String durationText(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    final hh = tr3('ч', 'соат', 'h');
    final mm = tr3('мин', 'дақ', 'min');
    if (h > 0 && m > 0) return '$h $hh $m $mm';
    if (h > 0) return '$h $hh';
    return '$m $mm';
  }

  // --- Мой день ---
  String get heroNextLesson =>
      tr3('Следующий урок', 'Дарси оянда', 'Next lesson');
  String get heroLessonRunning =>
      tr3('Идёт урок', 'Дарс идома дорад', 'Lesson in progress');
  String get heroBackToLesson =>
      tr3('Вернуться к уроку', 'Бозгашт ба дарс', 'Back to the lesson');
  String get heroNoMoreLessons => tr3('На сегодня уроков больше нет',
      'Барои имрӯз дарси дигар нест', 'No more lessons today');
  String get heroNoMoreLessonsHint => tr3(
      'Можно провести внеплановый урок или посмотреть расписание.',
      'Метавонед дарси иловагӣ гузаронед ё ҷадвалро бинед.',
      'You can run an extra lesson or check the schedule.');
  String lessonStartsIn(int minutes) {
    if (minutes <= 0)
      return tr3('начинается сейчас', 'ҳоло оғоз мешавад', 'starting now');
    final h = minutes ~/ 60;
    final m = minutes % 60;
    final t = h > 0
        ? (m > 0
            ? '$h ${tr3('ч', 'соат', 'h')} $m ${tr3('мин', 'дақ', 'min')}'
            : '$h ${tr3('ч', 'соат', 'h')}')
        : '$minutes ${tr3('мин', 'дақ', 'min')}';
    return tr3('через $t', 'баъди $t', 'in $t');
  }

  String get substitutionLabel => tr3('Замена', 'Иваз', 'Substitution');
  String get substitutionMore =>
      tr3('Подробнее о замене', 'Дар бораи иваз', 'About the substitution');
  String studentsCount(int n) => _plural(n, '$n ученик', '$n ученика',
      '$n учеников', '$n хонанда', '$n student', '$n students');

  String tileLessonsToday(int n) => _plural(n, 'урок сегодня', 'урока сегодня',
      'уроков сегодня', 'дарс имрӯз', 'lesson today', 'lessons today');
  String tileStudents(int n) => _plural(
      n, 'ученик', 'ученика', 'учеников', 'хонанда', 'student', 'students');
  String tileAccruedMonth(String monthShortName) => tr3(
      'начислено · $monthShortName',
      'ҳисобшуда · $monthShortName',
      'accrued · $monthShortName');

  String get attentionTitle =>
      tr3('Требует внимания', 'Диққатро талаб мекунад', 'Needs attention');
  String attentionUnmarked(String time) => tr3('Урок $time не отмечен',
      'Дарси $time қайд нашудааст', 'Lesson $time not marked');
  String attentionUnmarkedSub(String group) => tr3('$group · нужны отметки',
      '$group · қайдҳо лозиманд', '$group · marks needed');
  String get attentionMarkAction => tr3('Отметить', 'Қайд кардан', 'Mark');
  String attentionReviews(int n) => _plural(
      n,
      '$n работа на проверке',
      '$n работы на проверке',
      '$n работ на проверке',
      '$n кор барои санҷиш',
      '$n submission to review',
      '$n submissions to review');
  String get attentionReviewsSub => tr3('Домашние задания и тесты',
      'Вазифаҳои хонагӣ ва тестҳо', 'Homework and tests');
  String attentionInvitations(int n) =>
      tr3('Приглашений: $n', 'Даъватномаҳо: $n', 'Invitations: $n');
  String get attentionInvitationsSub => tr3('Центры ждут ответа',
      'Марказҳо ҷавоб интизоранд', 'Centers are waiting for a reply');

  String get timelineTitle =>
      tr3('Уроки сегодня', 'Дарсҳои имрӯз', 'Today\'s lessons');
  String get allSchedule =>
      tr3('Всё расписание', 'Ҷадвали пурра', 'Full schedule');
  String timelineProgress(int done, int total) => tr3(
      'проведён $done из $total',
      '$done аз $total гузаронида шуд',
      '$done of $total done');
  String get timelineUnmarked =>
      tr3('Не отмечен', 'Қайд нашудааст', 'Not marked');
  String get timelineNext => tr3('Далее', 'Минбаъд', 'Next');
  String get timelineNoLessons =>
      tr3('Сегодня уроков нет', 'Имрӯз дарс нест', 'No lessons today');
  String get guideLink => tr3('Как работать в кабинете',
      'Дастури кории кабинет', 'How to use the workspace');

  // --- Чаты ---
  String get chatsSearchHint => tr3('Найти родителя или группу',
      'Ҷустуҷӯи падару модар ё гурӯҳ', 'Find a parent or a group');
  String get chatFilterAll => tr3('Все', 'Ҳама', 'All');
  String get chatFilterParents => tr3('Родители', 'Падару модарон', 'Parents');
  String get chatFilterGroups => tr3('Группы', 'Гурӯҳҳо', 'Groups');
  String get chatFilterCenter => tr3('Центр', 'Марказ', 'Center');
  String groupChatSub(int parents) => tr3(
      'Чат группы · $parents ${_plural(parents, 'родитель', 'родителя', 'родителей', 'падару модар', 'parent', 'parents')}',
      'Чати гурӯҳ · $parents падару модар',
      'Group chat · $parents ${parents == 1 ? 'parent' : 'parents'}');
  String get chatsEmpty =>
      tr3('Чатов пока нет', 'Ҳоло чат нест', 'No chats yet');
  String get chatsEmptyHint => tr3(
      'Здесь появятся переписки с родителями, группами и центром.',
      'Дар ин ҷо мукотиба бо падару модарон, гурӯҳҳо ва марказ пайдо мешавад.',
      'Conversations with parents, groups and the center will appear here.');
  String get chatsNothingFound =>
      tr3('Ничего не найдено', 'Чизе ёфт нашуд', 'Nothing found');
  String get chatsComingSoon => tr3(
      'Переписка откроется в следующем обновлении',
      'Мукотиба дар навсозии оянда кушода мешавад',
      'Messaging opens in the next update');

  // --- Журнал урока ---
  String get journalMarkAll => tr3('Все были', 'Ҳама буданд', 'All present');
  String get attPresentFull => tr3('Присутствовал', 'Ҳозир буд', 'Present');
  String get attLateFull => tr3('Опоздал', 'Дер монд', 'Late');
  String get attAbsentFull =>
      tr3('Пропустил без причины', 'Бе сабаб набуд', 'Absent without reason');
  String get attExcusedFull =>
      tr3('Уважительная причина', 'Сабаби узрнок', 'Excused absence');
  String get journalNotStarted => tr3('Не начат', 'Оғоз нашуд', 'Not started');
  String get journalWindowClosed =>
      tr3('Окно закрыто', 'Тиреза баста', 'Window closed');
  String get toolTimer => tr3('Таймер', 'Таймер', 'Timer');
  String get toolRandom => tr3('Рандом', 'Тасодуфӣ', 'Random');
  String get toolTeams => tr3('Команды', 'Дастаҳо', 'Teams');
  String get toolPoints => tr3('Баллы', 'Холҳо', 'Points');
  String get toolMore => tr3('Ещё', 'Бештар', 'More');
  String journalTopic(String topic) =>
      tr3('Тема: $topic', 'Мавзӯъ: $topic', 'Topic: $topic');
  String get journalTopicEmpty => tr3(
      'Укажите тему занятия и ДЗ',
      'Мавзӯи дарс ва вазифаи хонагиро нависед',
      'Set the lesson topic and homework');
  String journalHomework(String hw) => tr3('ДЗ: $hw', 'Вазифа: $hw', 'HW: $hw');
  String get journalHomeworkEmpty => tr3('Домашнее задание не указано',
      'Вазифаи хонагӣ нишон дода нашудааст', 'No homework set');
  String get edit => tr3('Изменить', 'Таҳрир', 'Edit');
  String get addComment => tr3('+ Комментарий', '+ Шарҳ', '+ Comment');
  String get noComments => tr3('Без комментариев', 'Бе шарҳ', 'No comments');
  String gradeChip(int grade) =>
      tr3('Оценка $grade', 'Баҳо $grade', 'Grade $grade');
  String lateChip(int min) => tr3('$min мин', '$min дақ', '$min min');
  String get absentNote =>
      tr3('Пропуск без причины', 'Ғоиб бе сабаб', 'Absent without reason');
  String get excusedNote =>
      tr3('Уважительная причина', 'Сабаби узрнок', 'Excused absence');
  String get autosaveNote => tr3(
      'Отметки сохраняются на устройстве, в том числе без сети',
      'Қайдҳо дар дастгоҳ нигоҳ дошта мешаванд, ҳатто бе шабака',
      'Marks are kept on the device, even offline');
  String get journalLockedConducted => tr3(
      'Урок проведён: журнал закрыт для изменений.',
      'Дарс гузаронида шуд: журнал барои тағйирот баста аст.',
      'Lesson conducted: the journal is read-only.');
  String get journalSearchHint => tr('Поиск ученика по имени...',
      'Ҷустуҷӯи донишҷӯ бо ном...', 'Search student by name...');
  String get journalMore =>
      tr3('Ещё инструменты', 'Дигар абзорҳо', 'More tools');
  String journalFinishSummaryExcused(int n) =>
      tr3('Уважительная причина: $n', 'Сабаби узрнок: $n', 'Excused: $n');

  // --- Комментарий к ученику ---
  String get commentWhatWorked =>
      tr3('Что получилось', 'Чӣ хуб баромад', 'What went well');
  String get commentWhatHindered =>
      tr3('Что мешало', 'Чӣ халал мерасонд', 'What got in the way');
  String get commentLessonGrade =>
      tr3('Оценка за урок', 'Баҳо барои дарс', 'Lesson grade');
  String get commentOwn =>
      tr3('Свой комментарий', 'Шарҳи шахсӣ', 'Your own comment');
  String get commentHint => tr3(
      'Например: «Активно отвечал, но пришёл с опозданием»',
      'Масалан: «Фаъолона ҷавоб дод, аммо дер омад»',
      'E.g. “Answered actively but came late”');
  String get commentParentNotice => tr3(
      'Родитель получит короткое уведомление на своём языке. Телефоны и долги вы не видите: так устроена роль.',
      'Падару модар огоҳиномаи кӯтоҳро бо забони худ мегирад. Шумо телефон ва қарзҳоро намебинед: нақш чунин сохта шудааст.',
      'The parent gets a short notice in their language. You do not see phones or debts: that is how the role works.');
  String get commentMoreOptions =>
      tr3('Дополнительно', 'Иловагӣ', 'More options');
  String get commentGradeKind => tr3('Тип оценки', 'Навъи баҳо', 'Grade type');
  String get commentHwCheck =>
      tr3('Проверка ДЗ', 'Санҷиши вазифа', 'Homework check');
  String get commentGradeError => tr3('Оценка вне допустимого диапазона',
      'Баҳо берун аз ҳудуди иҷозатшуда', 'Grade is out of range');
  String get commentReportCenter => tr3('Сообщить администрации центра',
      'Ба маъмурияти марказ хабар додан', 'Notify the center administration');
  String get commentReportCenterHint => tr3(
      'Создаст сигнал в кабинете директора',
      'Дар кабинети директор сигнал месозад',
      'Creates a signal in the director cabinet');
  String get kindLesson => tr3('Урок', 'Дарс', 'Lesson');
  String get kindHomework => tr3('ДЗ', 'Вазифа', 'HW');
  String get kindExam => tr3('Контр./Экзамен', 'Санҷиш/Имтиҳон', 'Test/Exam');
  String get hwNone => tr3('Не задавалось', 'Дода нашуд', 'Not assigned');
  String get hwDone => tr3('Сдано', 'Супорид', 'Done');
  String get hwPartial => tr3('Частично', 'Қисман', 'Partial');
  String get hwNotDone => tr3('Не сделано', 'Иҷро нашуд', 'Not done');

  /// Подпись тега поведения. В данных тег хранится по-русски (канонический ключ),
  /// на экране показывается на языке интерфейса; неизвестный тег — как есть.
  String behaviorTagLabel(String tag) {
    const tg = {
      'Отлично вёл себя': 'Худро олиҷаноб дошт',
      'Активен на уроке': 'Дар дарс фаъол буд',
      'Помог группе': 'Ба гурӯҳ ёрӣ расонд',
      'Сдал ДЗ': 'Вазифаро супурд',
      'Отличная работа': 'Кори аъло',
      'Мешал на уроке': 'Дар дарс халал расонд',
      'Не делал ДЗ': 'Вазифаро иҷро накард',
      'Отвлекался (телефон)': 'Парешон буд (телефон)',
      'Без тетради': 'Бе дафтар',
      'Ушёл раньше': 'Барвақт рафт',
    };
    const en = {
      'Отлично вёл себя': 'Great behavior',
      'Активен на уроке': 'Active in class',
      'Помог группе': 'Helped the group',
      'Сдал ДЗ': 'Handed in homework',
      'Отличная работа': 'Excellent work',
      'Мешал на уроке': 'Disrupted the class',
      'Не делал ДЗ': 'Skipped homework',
      'Отвлекался (телефон)': 'Distracted (phone)',
      'Без тетради': 'No notebook',
      'Ушёл раньше': 'Left early',
    };
    return tr3(tag, tg[tag] ?? tag, en[tag] ?? tag);
  }

  // --- Итоги урока ---
  String get finishTitle =>
      tr3('Урок проведён', 'Дарс гузаронида шуд', 'Lesson conducted');
  String get finishActualDuration =>
      tr3('Фактическая длительность', 'Давомнокии воқеӣ', 'Actual duration');
  String finishPlanLine(String plan, String? start, String? end) {
    final p = tr3('По плану $plan', 'Тибқи нақша $plan', 'Planned $plan');
    if (start == null || end == null) return p;
    return tr3('$p · начало $start, конец $end', '$p · оғоз $start, анҷом $end',
        '$p · started $start, ended $end');
  }

  String get finishPresent => tr3('присутствовали', 'ҳозир буданд', 'present');
  String finishLate(int n) => _plural(
      n, 'опоздал', 'опоздали', 'опоздали', 'дер монданд', 'late', 'late');
  String get finishAbsent => tr3('не были', 'набуданд', 'absent');
  String get finishExcused => tr3('уважит.', 'узрнок', 'excused');
  String get finishWhatHappened =>
      tr3('Что уже произошло', 'Чӣ аллакай шуд', 'What has happened');
  String get finishParentsNotified => tr3('Родителям отправлены уведомления',
      'Ба падару модарон огоҳинома фиристода шуд', 'Parents were notified');
  String finishParentsNotifiedSub(int n) =>
      tr3('Сообщений: $n', 'Паёмҳо: $n', 'Messages: $n');
  String get finishParentsNone => tr3('Уведомления родителям не нужны',
      'Ба падару модарон огоҳинома лозим нест', 'No parent notices needed');
  String get finishParentsNoneSub => tr3('Все были, замечаний нет',
      'Ҳама буданд, эродҳо нест', 'Everyone attended, no remarks');
  String get finishAttendanceSaved => tr3('Посещаемость в карточке группы',
      'Ҳозирӣ дар корти гурӯҳ', 'Attendance in the group card');
  String get finishAttendanceSavedSub => tr3('Центр видит сводку по занятию',
      'Марказ хулосаи дарсро мебинад', 'The center sees the lesson summary');
  String get finishTopicSaved => tr3('Тема и домашнее задание сохранены',
      'Мавзӯъ ва вазифаи хонагӣ сабт шуд', 'Topic and homework saved');
  String get finishTopicMissing => tr3(
      'Тема и домашнее задание не указаны',
      'Мавзӯъ ва вазифаи хонагӣ нишон дода нашудаанд',
      'Topic and homework are not set');
  String get finishDone => tr3('Готово', 'Тайёр', 'Done');
  String get finishWriteParent =>
      tr3('Написать родителю', 'Ба падару модар навиштан', 'Message a parent');
  String get conductConfirmHint => tr3(
      'После завершения журнал закроется для изменений.',
      'Пас аз анҷом журнал барои тағйирот баста мешавад.',
      'After finishing, the journal becomes read-only.');

  // --- Замена ---
  String get substitutionTitle => tr3('Замена', 'Иваз', 'Substitution');
  String get substitutionKnowTitle =>
      tr3('Что важно знать', 'Чиро донистан муҳим аст', 'Good to know');
  String get substitutionPoint1 => tr3(
      'На дату замены вы видите группу коллеги, потом доступ закрывается.',
      'Дар санаи иваз шумо гурӯҳи ҳамкорро мебинед, баъд дастрасӣ баста мешавад.',
      'On the substitution date you see the colleague\'s group, then access closes.');
  String get substitutionPoint2 => tr3(
      'Оплата за занятие идёт по вашей схеме, занятие исключается из ведомости коллеги.',
      'Пардохт барои дарс тибқи схемаи шумо мегузарад ва дарс аз қайдномаи ҳамкор хориҷ мешавад.',
      'The lesson is paid under your scheme and removed from the colleague\'s statement.');
  String get substitutionPoint3 => tr3(
      'Телефонов родителей и долгов вы не видите.',
      'Телефони падару модарон ва қарзҳоро намебинед.',
      'You do not see parents\' phones or debts.');
  String get openJournalAction =>
      tr3('Открыть журнал', 'Кушодани журнал', 'Open the journal');

  /// Короткая подпись кнопки на карточке группы: помещается в одну строку на 360 px.
  String studentPointsLine(int n) =>
      tr3('Баллы: $n', 'Баллҳо: $n', 'Points: $n');
  String get groupJournalShort => tr3('Журнал', 'Журнал', 'Journal');

  // --- Группы ---
  String groupsMineTitle(int n) =>
      tr3('Мои группы · $n', 'Гурӯҳҳои ман · $n', 'My groups · $n');
  String get groupsFooter => tr3(
      'Группы коллег видны только при замене на дату занятия.',
      'Гурӯҳҳои ҳамкорон танҳо ҳангоми иваз дар санаи дарс намоён мешаванд.',
      'Colleagues\' groups are visible only when you substitute on the lesson date.');
  String get groupsSearchHint => tr3(
      'Поиск по группе, курсу или филиалу',
      'Ҷустуҷӯ аз рӯи гурӯҳ, курс ё филиал',
      'Search by group, course or branch');
  String groupsFilterAll(int n) => tr3('Все ($n)', 'Ҳама ($n)', 'All ($n)');
  String groupsFilterOwn(int n) =>
      tr3('Основные ($n)', 'Асосӣ ($n)', 'Own ($n)');
  String groupsFilterSub(int n) =>
      tr3('Замены ($n)', 'Иваз ($n)', 'Substitutions ($n)');
  String get groupsNotFound =>
      tr3('Группы не найдены', 'Гурӯҳ ёфт нашуд', 'No groups found');
  String get groupsNoneAssigned => tr3(
      'Учебный центр ещё не назначил вам группы.',
      'Маркази таълимӣ ҳанӯз гурӯҳ таъин накардааст.',
      'The center has not assigned groups to you yet.');
  String get groupsTryReset => tr3(
      'Попробуйте сбросить фильтр или изменить запрос.',
      'Филтрро тоза кунед ё дархостро тағйир диҳед.',
      'Try resetting the filter or changing the query.');
  String groupCourseLine(String course) =>
      tr3('Курс «$course»', 'Курс «$course»', 'Course "$course"');
  String get groupCourseNone =>
      tr3('Курс не прикреплён', 'Курс замима нашудааст', 'No course attached');
  String attendancePct(int pct) =>
      tr3('Посещаемость $pct%', 'Ҳозиршавӣ $pct%', 'Attendance $pct%');
  String get attendanceUnknown =>
      tr3('Посещаемость —', 'Ҳозиршавӣ —', 'Attendance —');
  String groupSubtitle(String center) =>
      tr3('Группа · $center', 'Гурӯҳ · $center', 'Group · $center');
  String get groupNoLessonForJournal => tr3('У группы нет ближайших занятий',
      'Гурӯҳ дарси наздик надорад', 'The group has no upcoming lessons');
  String get gradesAction => tr3('Оценки', 'Баҳоҳо', 'Grades');
  String studentsHeader(int n) =>
      tr3('Ученики · $n', 'Хонандагон · $n', 'Students · $n');
  String get attendancePeriodNote => tr3('посещаемость за 8 недель',
      'ҳозиршавӣ дар 8 ҳафта', 'attendance, last 8 weeks');
  String gradeScaleChip(int scale) =>
      tr3('$scale-балльная шкала', 'Шкалаи $scale-балла', '$scale-point scale');
  String get historyLoadFailed => tr3('Не удалось загрузить посещаемость',
      'Ҳозиршавӣ бор нашуд', 'Could not load attendance');

  // --- Оценки группы ---
  String get gradebookTitle =>
      tr3('Оценки группы', 'Баҳоҳои гурӯҳ', 'Group grades');
  String get gradebookLegend => tr3(
      'Шкала оценок задаётся центром. «б» — болел, оценки нет; «·» — оценки нет.',
      'Шкалаи баҳоро марказ муайян мекунад. «б» — бемор буд, баҳо нест; «·» — баҳо нест.',
      'The grade scale is set by the center. "s" — sick, no grade; "·" — no grade.');
  String get gradebookSickMark => tr3('б', 'б', 's');
  String get gradebookEmpty => tr3('Проведённых занятий пока нет',
      'Ҳоло дарси гузаронидашуда нест', 'No conducted lessons yet');
  String get gradebookEmptyHint => tr3(
      'Оценки появятся после первого проведённого занятия.',
      'Баҳоҳо пас аз аввалин дарси гузаронидашуда пайдо мешаванд.',
      'Grades will appear after the first conducted lesson.');

  // --- Карточка ученика ---
  String get studentCardTitle =>
      tr3('Карточка ученика', 'Корти хонанда', 'Student card');
  String get statAverageGrade =>
      tr3('средняя оценка', 'баҳои миёна', 'average grade');
  String get statPoints => tr3('баллов', 'хол', 'points');
  String statAbsences(int n) => tr3(
      _plural(n, 'пропуск', 'пропуска', 'пропусков', 'ғайбат', 'absence',
          'absences'),
      'ғайбат',
      n == 1 ? 'absence' : 'absences');
  String get recentLessons =>
      tr3('Последние занятия', 'Дарсҳои охирин', 'Recent lessons');
  String get noLessonsYet => tr3('Проведённых занятий пока нет',
      'Ҳоло дарси гузаронидашуда нест', 'No conducted lessons yet');
  String get studentPrivacyNote => tr3(
      'Телефоны родителей и данные об оплате преподавателю не показываются. Связь с родителем идёт через чат приложения.',
      'Телефони падару модар ва маълумоти пардохт ба омӯзгор нишон дода намешавад. Алоқа бо падару модар тавассути чати барнома мегузарад.',
      'Parents\' phones and payment data are not shown to teachers. Contact goes through the in-app chat.');
  String lessonMarkGrade(int grade) =>
      tr3('оценка $grade', 'баҳо $grade', 'grade $grade');
  String get parentChatUnavailable => tr3(
      'Чат с родителем этого ученика недоступен',
      'Чат бо падару модари ин хонанда дастнорас аст',
      'Chat with this student\'s parent is unavailable');
  String get noAttendanceData => '—';

  // --- Расписание ---
  String scheduleWeekSubtitle(DateTime from, DateTime to) {
    if (from.month == to.month) {
      return tr3(
          'Неделя ${from.day}–${to.day} ${_monthGen(to.month)}',
          'Ҳафта ${from.day}–${to.day} ${_monthGen(to.month)}',
          'Week ${from.day}–${to.day} ${_monthGen(to.month)}');
    }
    return tr3(
        'Неделя ${from.day} ${_monthGen(from.month)} – ${to.day} ${_monthGen(to.month)}',
        'Ҳафта ${from.day} ${_monthGen(from.month)} – ${to.day} ${_monthGen(to.month)}',
        'Week ${from.day} ${_monthGen(from.month)} – ${to.day} ${_monthGen(to.month)}');
  }

  String _monthGen(int month) {
    const ru = [
      'января',
      'февраля',
      'марта',
      'апреля',
      'мая',
      'июня',
      'июля',
      'августа',
      'сентября',
      'октября',
      'ноября',
      'декабря'
    ];
    final i = (month - 1).clamp(0, 11);
    return isEn
        ? monthLong(month)
        : (isTg ? monthLong(month).toLowerCase() : ru[i]);
  }

  String weekdayLong(int weekday) {
    final ru = [
      'Понедельник',
      'Вторник',
      'Среда',
      'Четверг',
      'Пятница',
      'Суббота',
      'Воскресенье'
    ];
    final tg = [
      'Душанбе',
      'Сешанбе',
      'Чоршанбе',
      'Панҷшанбе',
      'Ҷумъа',
      'Шанбе',
      'Якшанбе'
    ];
    final en = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday'
    ];
    final i = (weekday - 1).clamp(0, 6);
    return tr3(ru[i], tg[i], en[i]);
  }

  String dayHeading(DateTime d) =>
      '${weekdayLong(d.weekday)}, ${d.day} ${_monthGen(d.month)}';
  String scheduleLessonsCount(int n) => tr3(
      '$n ${_plural(n, 'урок', 'урока', 'уроков', 'дарс', 'lesson', 'lessons')}',
      '$n дарс',
      '$n ${n == 1 ? 'lesson' : 'lessons'}');
  String get scheduleFooter => tr3(
      'Расписание задаёт администратор центра: переносы и замены приходят сюда автоматически.',
      'Ҷадвалро администратори марказ муайян мекунад: интиқол ва иваз ба ин ҷо худкор меояд.',
      'The center administrator sets the schedule: reschedules and substitutions arrive here automatically.');
  String get scheduleNoLessonsDay => tr3(
      'В этот день уроков нет', 'Дар ин рӯз дарс нест', 'No lessons this day');

  // --- Чаты: переписка ---
  String get chatsNewMessage =>
      tr3('Новое сообщение', 'Паёми нав', 'New message');
  String get chatToday => tr3('Сегодня', 'Имрӯз', 'Today');
  String get chatYou => tr3('Вы', 'Шумо', 'You');
  String get chatInputHint => tr3('Сообщение', 'Паём', 'Message');
  String get chatSendAction => tr3('Отправить', 'Фиристодан', 'Send');
  String get chatThreadEmpty => tr3(
      'Сообщений пока нет. Напишите первым.',
      'Ҳоло паём нест. Аввал шумо нависед.',
      'No messages yet. Write the first one.');
  List<String> get chatQuickReplies => [
        tr3('Материалы пришлю', 'Маводро мефиристам',
            'I will send the materials'),
        tr3('ДЗ не сдано', 'Вазифаи хонагӣ супорида нашуд',
            'Homework not submitted'),
        tr3('Хорошая работа', 'Кори хуб', 'Good work'),
        tr3('Вопрос по оценке', 'Савол оид ба баҳо',
            'Question about the grade'),
      ];
  String get chatSendFailed => tr3('Не удалось отправить сообщение',
      'Паём фиристода нашуд', 'Could not send the message');
  String get newChatGroupsTitle => tr3('Группы', 'Гурӯҳҳо', 'Groups');
  String get newChatParentsTitle => tr3('Родители ваших учеников',
      'Падару модарони хонандагони шумо', 'Parents of your students');
  String get newChatCenterTitle => tr3('Центр', 'Марказ', 'Center');
  String get newChatPrivacy => tr3(
      'Номера телефонов скрыты: общение идёт внутри приложения.',
      'Рақамҳои телефон пинҳонанд: муошират дар дохили барнома мегузарад.',
      'Phone numbers are hidden: conversation stays inside the app.');
  String get newChatNothing =>
      tr3('Никого не найдено', 'Касе ёфт нашуд', 'Nobody found');

  // --- Материалы: вкладки, фильтры, курсы ---
  String get matTabLessons => tr3('Занятия', 'Дарсҳо', 'Lessons');
  String get matTabMyCourses => tr3('Мои курсы', 'Курсҳои ман', 'My courses');
  String get matTabCatalog =>
      tr3('Каталог центра', 'Феҳристи марказ', 'Center catalog');
  String get matAllGroups => tr3('Все группы', 'Ҳама гурӯҳҳо', 'All groups');
  String get matKindAll => tr3('Все', 'Ҳама', 'All');
  String get matKindVideo => tr3('Видео', 'Видео', 'Video');
  String get matSearchLabel => tr3('Поиск', 'Ҷустуҷӯ', 'Search');
  String get matFiltersLabel => tr3('Фильтры', 'Филтрҳо', 'Filters');
  String get matFiltersTitle => tr3('Фильтры', 'Филтрҳо', 'Filters');
  String get matFiltersSubtitle =>
      tr3('Материалы группы', 'Маводи гурӯҳ', 'Group materials');
  String get matFilterType => tr3('Тип', 'Навъ', 'Type');
  String get matFilterGroup => tr3('Группа', 'Гурӯҳ', 'Group');
  String get matFilterName => tr3('Название', 'Ном', 'Title');
  String get matFilterNameHint =>
      tr3('Например: циклы', 'Масалан: даврҳо', 'For example: loops');
  String get matFiltersReset => tr3('Сбросить', 'Бекор кардан', 'Reset');
  String get matFiltersShow => tr3('Показать', 'Нишон додан', 'Show');
  String get matGrouping => tr3('Группировка', 'Гурӯҳбандӣ', 'Grouping');
  String get matGroupByCourse =>
      tr3('По разделам курса', 'Аз рӯи бахшҳои курс', 'By course sections');
  String get matGroupByDate => tr3('По датам', 'Аз рӯи санаҳо', 'By date');
  String get matGroupFlat => tr3('Списком', 'Рӯйхат', 'Flat list');
  String get matFormatLabel =>
      tr3('Формат материалов', 'Шакли мавод', 'Material format');
  String get matCourseSearchHint => tr3('Название, предмет, автор',
      'Ном, фан, муаллиф', 'Title, subject, author');
  String get matCatalogNote => tr3(
      'Здесь курсы центра, на использование которых вам дано разрешение. Для просмотра, без правок.',
      'Дар ин ҷо курсҳои марказ, ки ба шумо барои истифода иҷозат дода шудааст. Танҳо барои дидан, бе таҳрир.',
      'Center courses you are allowed to use. View only, no editing.');
  String get matAllowedForYou =>
      tr3('разрешено вам', 'ба шумо иҷозат аст', 'allowed for you');
  String matGroupBadge(String name) =>
      tr3('группа: $name', 'гурӯҳ: $name', 'group: $name');
  String get matFavoriteAdd =>
      tr3('В избранное', 'Ба дӯстдоштаҳо', 'Add to favorites');
  String get matFavoriteRemove => tr3('Убрать из избранного',
      'Аз дӯстдоштаҳо хориҷ кардан', 'Remove from favorites');
  String get matPreview =>
      tr3('Быстрый просмотр', 'Дидани тез', 'Quick preview');

  // --- Карточка курса ---
  String get matAttachToGroup =>
      tr3('Привязать к группе', 'Ба гурӯҳ пайваст кардан', 'Attach to group');
  String get matCourseStructure =>
      tr3('Структура курса', 'Сохтори курс', 'Course structure');
  String get matAddSection =>
      tr3('Добавить раздел', 'Илова кардани бахш', 'Add section');
  String get matLessonShort => tr3('Урок', 'Дарс', 'Lesson');
  String get matAddMaterial =>
      tr3('Добавить материал', 'Илова кардани мавод', 'Add material');
  String get matAuthorPrefix => tr3('Автор', 'Муаллиф', 'Author');

  // --- Привязка курса к группе ---
  String get matAttachIntro => tr3(
      'К группе прикрепляется один курс. Прежний будет откреплён одним действием.',
      'Ба гурӯҳ як курс пайваст мешавад. Курси пештара бо як амал ҷудо мешавад.',
      'One course is attached to a group. The previous one is detached in one action.');
  String get matAttachNoGroups => tr3('У вас пока нет групп',
      'Шумо ҳоло гурӯҳ надоред', 'You have no groups yet');
  String get matAttachNoCourse =>
      tr3('курс не привязан', 'курс пайваст нашудааст', 'no course attached');
  String get matAttachAlready => tr3('этот курс уже привязан',
      'ин курс аллакай пайваст аст', 'this course is already attached');
  String matAttachCurrent(String title) =>
      tr3('сейчас: $title', 'ҳозир: $title', 'now: $title');
  String get matAttachVisibility => tr3(
      'Материалы курса станут видны ученикам группы. Запись попадёт в журнал аудита.',
      'Маводи курс ба хонандагони гурӯҳ намоён мешавад. Сабт ба журнали аудит меояд.',
      'Course materials become visible to the group students. The action is written to the audit log.');
  String matAttachReplaceWarning(String old) => tr3(
      'Курс «$old» будет откреплён. Собственные материалы и результаты группы сохранятся.',
      'Курси «$old» ҷудо карда мешавад. Маводи худӣ ва натиҷаҳои гурӯҳ нигоҳ дошта мешаванд.',
      'Course "$old" will be detached. The group own materials and results are kept.');
  String get matAttachGo => tr3('Привязать', 'Пайваст кардан', 'Attach');
  String get matAttachReplace =>
      tr3('Заменить курс', 'Иваз кардани курс', 'Replace course');
  String matAttachedSnack(String course, String group) => tr3(
      'Курс «$course» привязан к группе «$group»',
      'Курси «$course» ба гурӯҳи «$group» пайваст шуд',
      'Course "$course" attached to group "$group"');

  // --- Передача в центр ---
  String get matTransferWhat =>
      tr3('Что произойдёт', 'Чӣ мешавад', 'What will happen');
  String matTransferExplain(String center) => tr3(
      'Курс станет доступен в каталоге центра «$center». Администратор сможет выдавать его другим преподавателям.',
      'Курс дар феҳристи маркази «$center» дастрас мешавад. Маъмур метавонад онро ба дигар муаллимон диҳад.',
      'The course becomes available in the catalog of "$center". The administrator can grant it to other teachers.');
  String get matTransferKept => tr3(
      'Ваши ученики и оценки не изменятся. Автором останетесь вы.',
      'Хонандагон ва баҳоҳои шумо тағйир намеёбанд. Муаллиф шумо мемонед.',
      'Your students and grades do not change. You stay the author.');
  String get matTransferPickCenter =>
      tr3('Выберите центр', 'Марказро интихоб кунед', 'Choose a center');
  String get matTransferAlready => tr3(
      'курс уже передан в этот центр',
      'курс ба ин марказ аллакай дода шудааст',
      'course already transferred to this center');
  String get matTransferCatalogOf => tr3(
      'каталог этого центра', 'феҳристи ин марказ', 'catalog of this center');
  String get matTransferFree => tr3(
      'Передача бесплатна. Редактировать курс смогут автор и администраторы центра.',
      'Додан ройгон аст. Курсро муаллиф ва маъмурони марказ таҳрир карда метавонанд.',
      'Transfer is free. The author and the center administrators can edit the course.');
  String get matTransferGo => tr3('Передать', 'Додан', 'Transfer');

  // --- Новый раздел / курс / материал ---
  String get matNewSection => tr3('Новый раздел', 'Бахши нав', 'New section');
  String get matSectionName =>
      tr3('Название раздела', 'Номи бахш', 'Section name');
  String get matSectionNameHint =>
      tr3('Например: Повторение', 'Масалан: Такрор', 'For example: Review');
  String get matFirstLesson => tr3('Первый урок (необязательно)',
      'Дарси аввал (ихтиёрӣ)', 'First lesson (optional)');
  String get matFirstLessonHint => tr3(
      'Например: Урок 1. Что такое функция',
      'Масалан: Дарси 1. Функсия чист',
      'For example: Lesson 1. What is a function');
  String get matDurationMin =>
      tr3('Длительность, мин', 'Давомнокӣ, дақ', 'Duration, min');
  String get matSectionNote => tr3(
      'Раздел сразу появится в структуре курса, счётчики уроков и материалов пересчитаются.',
      'Бахш фавран дар сохтори курс пайдо мешавад, ҳисобкунакҳо нав мешаванд.',
      'The section appears in the course structure at once, lesson and material counters are recalculated.');
  String get matAddSectionGo => tr3('Добавить', 'Илова кардан', 'Add');
  String get matNewCourse => tr3('Новый курс', 'Курси нав', 'New course');
  String get matCourseNote => tr3(
      'Курс будет в «Моих курсах». Потом его можно привязать к группе или передать в центр.',
      'Курс дар «Курсҳои ман» мемонад. Баъд онро ба гурӯҳ пайваст кардан ё ба марказ додан мумкин аст.',
      'The course stays in "My courses". Later you can attach it to a group or transfer it to the center.');
  String get matCourseLevel => tr3('Уровень', 'Сатҳ', 'Level');
  String get matNewMaterial =>
      tr3('Новый материал', 'Мавод нав', 'New material');
  String get matMaterialType =>
      tr3('Тип материала', 'Навъи мавод', 'Material type');
  String get matMaterialOwnership => tr3(
      'Материал принадлежит центру: редактировать его могут автор и администратор.',
      'Мавод ба марказ тааллуқ дорад: онро муаллиф ва маъмур таҳрир карда метавонад.',
      'The material belongs to the center: the author and the administrator can edit it.');
  String get matPublish => tr3('Опубликовать', 'Нашр кардан', 'Publish');
  String get matSaving => tr3('Сохранение…', 'Сабт шуда истодааст…', 'Saving…');
  String get matNameRequired =>
      tr3('Укажите название', 'Номро нависед', 'Enter a title');

  // --- Просмотр материала ---
  String get matWhoOpened => tr3('Кто открыл', 'Кӣ кушод', 'Who opened');
  String get matRemindUnopened => tr3('Напомнить не открывшим',
      'Ба накушодагон хотиррасон кунед', 'Remind those who have not opened');
  String get matRemindUnavailable => tr3(
      'Недоступно: напоминания пока не поддерживаются сервером',
      'Дастнорас: сервер ҳоло ёддоштҳоро дастгирӣ намекунад',
      'Unavailable: the server does not support reminders yet');
  String matReminderSent(int n) => tr3(
      'Напоминание подготовлено для $n уч. (демо: отправка не выполняется)',
      'Ёддошт барои $n хонанда омода шуд (демо: фиристода намешавад)',
      'Reminder prepared for $n students (demo: nothing is sent)');

  // --- Конструктор теста ---
  String get matQuizAutoGrade =>
      tr3('Автопроверка', 'Санҷиши худкор', 'Auto-check');
  String get matQuizScoreToJournal => tr3('Балл идёт в журнал',
      'Хол ба журнал меравад', 'The score goes to the journal');
}
