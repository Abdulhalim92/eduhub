import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/design/paginated_list.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../../core/journal/schedule_logic.dart';
import '../shared/staff_invitations_screen.dart';
import 'day_lessons_screen.dart';
import 'lesson_journal_screen.dart';
import 'review_queue_screen.dart';
import 'salary_month_screen.dart';
import 'schedule_calendar_screen.dart';

/// Вкладка «Сегодня»: командный пульт преподавателя (статус дня, быстрые переходы, уроки).
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  late String? _selectedDayIso; // null = все 7 дней
  String _statusFilter = 'all'; // all | planned | conducted
  bool _openingLesson = false;
  int _pendingReviews = 0;

  @override
  void initState() {
    super.initState();
    _selectedDayIso = _todayIso();
    _loadPendingReviewsCount();
  }

  Future<void> _loadPendingReviewsCount() async {
    try {
      final list = await widget.appState.listPendingReviews();
      if (mounted) {
        setState(() => _pendingReviews = list.length);
      }
    } catch (_) {
      // Если очередь проверки недоступна для центра/офлайн — тихо скрываем счётчик.
    }
  }

  Future<void> _refresh() async {
    await widget.appState.refreshTeacherWorkspace();
    await _loadPendingReviewsCount();
  }

  Future<void> _openSlot(LessonSlot slot) async {
    if (_openingLesson) return;
    final s = L10n.of(context);
    setState(() => _openingLesson = true);
    try {
      final detail = await widget.appState.openOrLoadLesson(slot);
      final matched = widget.appState.groups.where((g) => g.id == slot.groupId);
      final group = matched.isNotEmpty ? matched.first : null;
      if (!mounted) return;
      // Журнал занятия: экран с несохранённым вводом, нижнее меню скрыто.
      await pushFullScreen<void>(
        context,
        (_) => LessonJournalScreen(
          appState: widget.appState,
          initialDetail: detail,
          groupName: slot.groupName,
          courseName: slot.courseName,
          gradeScale: group?.gradeScale ?? 5,
        ),
      );
    } catch (e) {
      if (mounted) _showError(formatUserError(e, s));
    } finally {
      if (mounted) setState(() => _openingLesson = false);
    }
  }

  /// Переход на страницу списка занятий (в навигаторе вкладки — нижнее меню остаётся, #5).
  void _openDayLessons(String title, List<LessonSlot> slots) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DayLessonsScreen(
          appState: widget.appState,
          title: title,
          slots: slots,
        ),
      ),
    );
  }

  /// Переход на ведомость текущего месяца (в навигаторе вкладки с «Назад», без дублирования вкладки «Зарплата»).
  void _openSalarySheet() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SalaryMonthScreen(appState: widget.appState),
      ),
    );
  }

  Future<void> _openAdHocDialog() async {
    final groups = widget.appState.groups;
    if (groups.isEmpty) return;
    var chosen = groups.first;
    final s = L10n.of(context);
    final todayStr = _todayIso();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(s.adHocLesson),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<int>(
                initialValue: chosen.id,
                decoration: InputDecoration(labelText: s.tabGroups),
                items: groups
                    .map((g) =>
                        DropdownMenuItem(value: g.id, child: Text(g.name)))
                    .toList(),
                onChanged: (id) {
                  if (id != null) {
                    setDlg(() => chosen = groups.firstWhere((g) => g.id == id));
                  }
                },
              ),
              const SizedBox(height: 10),
              Text(
                'Дата: $todayStr (вне расписания, adHoc)',
                style: TextStyle(fontSize: 12, color: context.inkSubtle),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.openJournal),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    setState(() => _openingLesson = true);
    try {
      final detail = await widget.appState.openAdHocLesson(chosen.id, todayStr);
      if (!mounted) return;
      // Журнал занятия: экран с несохранённым вводом, нижнее меню скрыто.
      await pushFullScreen<void>(
        context,
        (_) => LessonJournalScreen(
          appState: widget.appState,
          initialDetail: detail,
          groupName: chosen.name,
          courseName: chosen.course,
          gradeScale: chosen.gradeScale,
        ),
      );
    } catch (e) {
      if (mounted) _showError(formatUserError(e, s));
    } finally {
      if (mounted) setState(() => _openingLesson = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        backgroundColor: LiniyaColors.red700,
      ),
    );
  }

  String _isoFor(DateTime n) =>
      '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';

  String _todayIso() => _isoFor(DateTime.now());

  String _weekdayShort(int weekday) {
    const names = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    return names[(weekday - 1).clamp(0, 6)];
  }

  String _greeting(AppStrings s, DateTime now) {
    final h = now.hour;
    if (h < 12) return s.tr3('Доброе утро', 'Субҳ ба хайр', 'Good morning');
    if (h < 18) return s.tr3('Добрый день', 'Рӯз ба хайр', 'Good afternoon');
    return s.tr3('Добрый вечер', 'Шом ба хайр', 'Good evening');
  }

  String _humanToday(AppStrings s, DateTime now) =>
      '${_weekdayShort(now.weekday)}, ${now.day} ${s.monthShort(now.month)}';

  void _showQuickGuide(BuildContext context, AppStrings s) {
    final cs = Theme.of(context).colorScheme;
    final steps = [
      (
        icon: Icons.play_lesson_outlined,
        title: s.tr3(
          '1. Проведите урок в 3 шага',
          '1. Дарсро дар 3 қадам гузаронед',
          '1. Run a lesson in 3 steps',
        ),
        body: s.tr3(
          'Откройте карточку урока → нажмите «Начать урок» → отметьте посещаемость, оценки и тему → нажмите «Закончить урок».',
          'Корти дарсро кушоед → «Оғози дарс»-ро пахш кунед → ҳозиршавӣ ва баҳоро қайд кунед → «Анҷоми дарс».',
          'Open a lesson card → tap Start lesson → record attendance, grades, and topic → Finish lesson.',
        ),
      ),
      (
        icon: Icons.view_week_outlined,
        title: s.tr3(
          '2. Расписание по всем центрам',
          '2. Ҷадвал дар ҳамаи марказҳо',
          '2. Cross-center schedule',
        ),
        body: s.tr3(
          'Кнопка «Всё расписание» показывает неделю списком или таймлайном, сразу подсвечивая свободные окна и накладки между центрами.',
          'Тугмаи «Ҷадвали пурра» ҳафтаро бо рӯйхат ё таймлайн нишон медиҳад.',
          'Full schedule shows week agenda or timeline, highlighting free windows and center overlaps.',
        ),
      ),
      (
        icon: Icons.rate_review_outlined,
        title: s.tr3(
          '3. Проверка ДЗ и тестов',
          '3. Санҷиши вазифа ва тестҳо',
          '3. Homework & test grading',
        ),
        body: s.tr3(
          'Раздел «На проверке» собирает все сданные работы учеников в одном месте. Новые материалы, ДЗ и тесты добавляются во вкладке «Материалы».',
          'Бахши «Барои санҷиш» ҳамаи корҳои супоридашударо ҷамъ мекунад.',
          'Review queue gathers all student submissions. Create new materials, homework and tests in Materials.',
        ),
      ),
      (
        icon: Icons.apartment_outlined,
        title: s.tr3(
          '4. Переключение центра и зарплата',
          '4. Ивази марказ ва маош',
          '4. Switch centers & salary',
        ),
        body: s.tr3(
          'Если вы ведёте в нескольких центрах, нажмите на название центра вверху экрана. Все начисления и прогнозы — во вкладке «Зарплата».',
          'Агар дар якчанд марказ кор кунед, ба номи марказ дар боло пахш кунед.',
          'Tap the center title at the top to switch centers. Track accruals and forecasts in Salary.',
        ),
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.tr3(
                  'Как работать в кабинете',
                  'Дастури кории омӯзгор',
                  'Quick workspace guide',
                ),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              for (final st in steps)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: ctx.infoBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(st.icon, size: 19, color: cs.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              st.title,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: cs.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              st.body,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: ctx.inkSubtle,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(s.tr3('Понятно', 'Фаҳмо', 'Got it')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionsStrip(
      BuildContext context, AppStrings s, ColorScheme cs) {
    final pendingInv = widget.appState.pendingStaffInvitationsCount;
    return SizedBox(
      key: const Key('todayQuickActions'),
      height: 76,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _QuickActionTile(
            key: const Key('openCalendar'),
            icon: Icons.view_week_outlined,
            label: s.calendarOpenAction,
            subtitle: s.tr3('Все центры', 'Ҳамаи марказҳо', 'All centers'),
            iconBg: context.infoBg,
            iconFg: cs.primary,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    ScheduleCalendarScreen(appState: widget.appState),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _QuickActionTile(
            key: const Key('todayReviewQueue'),
            icon: Icons.rate_review_outlined,
            label: s.tr3('На проверке', 'Барои санҷиш', 'To review'),
            subtitle: _pendingReviews > 0
                ? '$_pendingReviews ${s.tr3('ожидает', 'интизор', 'pending')}'
                : s.tr3('ДЗ и тесты', 'Вазифа ва тест', 'HW & quizzes'),
            iconBg: _pendingReviews > 0 ? context.warningBg : context.altSurface,
            iconFg: _pendingReviews > 0 ? context.warningFg : cs.onSurface,
            badgeCount: _pendingReviews,
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReviewQueueScreen(appState: widget.appState),
                ),
              );
              if (mounted) _loadPendingReviewsCount();
            },
          ),
          if (pendingInv > 0) ...[
            const SizedBox(width: 8),
            _QuickActionTile(
              key: const Key('todayInvitationsTile'),
              icon: Icons.mark_email_unread_outlined,
              label: s.tr3('Приглашения', 'Даъватҳо', 'Invites'),
              subtitle: '$pendingInv ${s.tr3('новых', 'нав', 'new')}',
              iconBg: context.warningBg,
              iconFg: context.warningFg,
              badgeCount: pendingInv,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      StaffInvitationsScreen(appState: widget.appState),
                ),
              ),
            ),
          ],
          if (widget.appState.groups.isNotEmpty) ...[
            const SizedBox(width: 8),
            _QuickActionTile(
              key: const Key('todayAdHocTile'),
              icon: Icons.add_circle_outline,
              label: s.tr3('Доп. урок', 'Дарси иловагӣ', 'Extra lesson'),
              subtitle: s.tr3('Вне графика', 'Ғайринақша', 'Ad-hoc'),
              iconBg: context.altSurface,
              iconFg: cs.onSurface,
              onTap: _openAdHocDialog,
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final sess = widget.appState.session;
    final now = DateTime.now();
    final todayIso = _todayIso();

    final periodSlots = _selectedDayIso == null
        ? widget.appState.slots
        : widget.appState.slots
            .where((sl) => sl.date == _selectedDayIso)
            .toList();

    final visibleSlots = periodSlots.where((sl) {
      if (_statusFilter == 'planned') return !sl.isConducted;
      if (_statusFilter == 'conducted') return sl.isConducted;
      return true;
    }).toList();

    final todayAll =
        widget.appState.slots.where((sl) => sl.date == todayIso).toList();
    final todayConducted =
        todayAll.where((sl) => sl.isConducted).toList();
    final running = inProgressSlot(widget.appState.slots);
    final nextPlanned = nextLessonSlot(widget.appState.slots, now);

    // Ведомость на вкладке «Сегодня» показывает начисления за текущий месяц (а не всё время).
    final thisMonthDirams = widget.appState.accruals
        .where((a) => a.at.year == now.year && a.at.month == now.month)
        .fold<int>(0, (sum, a) => sum + a.amountDirams);

    final dayButtons = List.generate(7, (idx) {
      final d = now.add(Duration(days: idx));
      final iso = _isoFor(d);
      final label = idx == 0
          ? s.tabToday
          : (idx == 1 ? 'Завтра' : '${_weekdayShort(d.weekday)} ${d.day}');
      return (iso: iso, label: label);
    });

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SummaryPanel(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_greeting(s, now)}, ${sess?.name ?? 'преподаватель'}',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                              color: context.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${_humanToday(s, now)} · ${s.tr3('Групп в работе', 'Гурӯҳҳо', 'Active groups')}: ${widget.appState.groups.length}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: context.inkSubtle,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('teacherQuickGuide'),
                      tooltip: s.tr3(
                        'Гид по кабинету',
                        'Дастури кабинет',
                        'Workspace guide',
                      ),
                      onPressed: () => _showQuickGuide(context, s),
                      icon: Icon(
                        Icons.help_outline,
                        size: 20,
                        color: context.inkSubtle,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        key: const Key('kpiTodayLessons'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openDayLessons(
                          s.tr3('Уроки сегодня', 'Дарсҳои имрӯз',
                              'Today lessons'),
                          todayAll,
                        ),
                        child: StatKpiTile(
                          icon: Icons.today_outlined,
                          value: '${todayAll.length}',
                          label: 'Сегодня уроков',
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        key: const Key('kpiTodayDone'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openDayLessons(
                          '${s.statusConducted} · ${s.tabToday}',
                          todayConducted,
                        ),
                        child: StatKpiTile(
                          icon: Icons.check_circle_outline,
                          value: '${todayConducted.length}',
                          label: 'Проведено',
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        key: const Key('kpiMonthSalary'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: _openSalarySheet,
                        child: StatKpiTile(
                          icon: Icons.payments_outlined,
                          value: Dirams.format(
                            thisMonthDirams,
                            currencyLabel: s.somoniShort,
                          ),
                          label: 'Ведомость',
                        ),
                      ),
                    ),
                  ],
                ),
                if (todayAll.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Builder(builder: (_) {
                    final todayDone = todayConducted.length;
                    final pct = (todayDone / todayAll.length).clamp(0.0, 1.0);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              s.tr3(
                                'План дня: $todayDone из ${todayAll.length}',
                                'Нақшаи рӯз: $todayDone аз ${todayAll.length}',
                                'Today progress: $todayDone of ${todayAll.length}',
                              ),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: context.inkSubtle,
                              ),
                            ),
                            Text(
                              '${(pct * 100).round()}%',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: context.accent,
                                fontFeatures: LiniyaType.tabular,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(LiniyaRadii.pill),
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 6,
                            backgroundColor: context.hairline,
                            color: context.accent,
                          ),
                        ),
                      ],
                    );
                  }),
                ],
                if (running != null) ...[
                  const SizedBox(height: 12),
                  _FocusLessonBanner(
                    slot: running,
                    isRunning: true,
                    button: ElevatedButton.icon(
                      key: const Key('runningLessonButton'),
                      onPressed:
                          _openingLesson ? null : () => _openSlot(running),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.successFg,
                        foregroundColor: context.successBg,
                      ),
                      icon: const Icon(Icons.timer_outlined, size: 18),
                      label: Text(
                        s.lessonInProgressButton(
                            running.groupName, running.startTime),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ] else if (nextPlanned != null) ...[
                  const SizedBox(height: 12),
                  _FocusLessonBanner(
                    slot: nextPlanned,
                    isRunning: false,
                    button: ElevatedButton.icon(
                      key: const Key('nextLessonButton'),
                      onPressed:
                          _openingLesson ? null : () => _openSlot(nextPlanned),
                      icon: const Icon(Icons.play_lesson_outlined, size: 18),
                      label: Text(
                        s.nextLessonButton(
                            nextPlanned.groupName, nextPlanned.startTime),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          _buildQuickActionsStrip(context, s, cs),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.todayLessons,
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.altSurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${visibleSlots.length}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.inkSubtle,
                    fontFeatures: LiniyaType.tabular,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ...dayButtons.map(
                  (d) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(d.label),
                      selected: _selectedDayIso == d.iso,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) =>
                          setState(() => _selectedDayIso = d.iso),
                    ),
                  ),
                ),
                ChoiceChip(
                  label: const Text('7 дн.'),
                  selected: _selectedDayIso == null,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _selectedDayIso = null),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: Text('Все (${periodSlots.length})'),
                  selected: _statusFilter == 'all',
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _statusFilter = 'all'),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: Text(s.statusPlanned),
                  selected: _statusFilter == 'planned',
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _statusFilter = 'planned'),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: Text(s.statusConducted),
                  selected: _statusFilter == 'conducted',
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) =>
                      setState(() => _statusFilter = 'conducted'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (visibleSlots.isEmpty)
            EmptyStateIllustration(
              title: s.noLessonsToday,
              subtitle:
                  'Откройте внеплановое занятие или выберите вкладку «7 дн.»',
              actionLabel:
                  widget.appState.groups.isEmpty ? null : s.adHocLesson,
              onAction:
                  widget.appState.groups.isEmpty ? null : _openAdHocDialog,
            )
          else ...[
            PaginatedSection<LessonSlot>(
              items: visibleSlots,
              resetKey: '$_selectedDayIso|$_statusFilter',
              itemBuilder: (context, slot, _) =>
                  teacherLessonCard(context, s, cs, slot, () => _openSlot(slot)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed:
                  widget.appState.groups.isEmpty ? null : _openAdHocDialog,
              icon: const Icon(Icons.add),
              label: Text(s.adHocLesson),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.iconBg,
    required this.iconFg,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final Color iconBg;
  final Color iconFg;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 158,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.hairline),
          ),
          child: Row(
            children: [
              Badge(
                isLabelVisible: badgeCount > 0,
                label: Text('$badgeCount'),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 19, color: iconFg),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: context.inkSubtle,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Тональный блок фокуса внутри Hero-панели «Сегодня»: показывает курс/филиал
/// и время слота для текущего или ближайшего занятия.
class _FocusLessonBanner extends StatelessWidget {
  const _FocusLessonBanner({
    required this.slot,
    required this.isRunning,
    required this.button,
  });

  final LessonSlot slot;
  final bool isRunning;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final end = slotEndTime(slot.startTime, slot.durationMin);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isRunning ? context.successBg : context.altSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isRunning
              ? context.successFg.withValues(alpha: 0.3)
              : context.hairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isRunning ? Icons.radio_button_checked : Icons.schedule,
                size: 15,
                color: isRunning ? context.successFg : context.accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${slot.startTime}–$end · ${slot.courseName} · ${slot.branchName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isRunning ? context.successFg : context.inkSubtle,
                    fontFeatures: LiniyaType.tabular,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          button,
        ],
      ),
    );
  }
}

/// Вычисляет время окончания занятия `HH:MM` из `startTime` и `durationMin`.
String slotEndTime(String startTime, int durationMin) {
  final parts = startTime.split(':');
  if (parts.length != 2) return '';
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return '';
  final total = h * 60 + m + durationMin;
  final eh = ((total ~/ 60) % 24).toString().padLeft(2, '0');
  final em = (total % 60).toString().padLeft(2, '0');
  return '$eh:$em';
}

/// Человекочитаемая дата слота для карточки: «Сегодня», «Завтра» или `dd.MM`.
String formatSlotDateLabel(AppStrings s, String iso) {
  final now = DateTime.now();
  String toIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  if (iso == toIso(now)) return s.tabToday;
  if (iso == toIso(now.add(const Duration(days: 1)))) {
    return s.tr3('Завтра', 'Пагоҳ', 'Tomorrow');
  }
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  return '${parsed.day} ${s.monthShort(parsed.month)}';
}

/// Карточка занятия (презентационная): полоса статуса, время с концом, статус, группа, курс/филиал.
/// Общая для вкладки «Сегодня», «Занятия дня» и «Календаря», поэтому вынесена из State.
Widget teacherLessonCard(
    BuildContext context, AppStrings s, ColorScheme cs, LessonSlot slot,
    VoidCallback onTap, {String? centerName}) {
  final conducted = slot.isConducted;
  final running = slot.isInProgress;
  final endTime = slotEndTime(slot.startTime, slot.durationMin);
  final statusBg = conducted
      ? context.successBg
      : (running ? context.infoBg : context.warningBg);
  final statusFg = conducted
      ? context.successFg
      : (running ? context.infoFg : context.warningFg);
  final statusText = conducted
      ? s.statusConducted
      : (running ? s.lessonInProgressBadge : s.statusPlanned);
  final stripeColor = conducted
      ? context.successFg
      : (running ? context.accent : LiniyaColors.accent500);
  final dateLabel = formatSlotDateLabel(s, slot.date);

  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: stripeColor),
              SizedBox(
                width: 72,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      slot.startTime,
                      style: TextStyle(
                        color: running ? context.accent : context.ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        fontFeatures: LiniyaType.tabular,
                      ),
                    ),
                    if (endTime.isNotEmpty)
                      Text(
                        endTime,
                        style: TextStyle(
                          color: context.inkSubtle,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: LiniyaType.tabular,
                        ),
                      ),
                  ],
                ),
              ),
              VerticalDivider(width: 1, color: context.hairline),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              [
                                '$dateLabel · ${slot.durationMin} мин',
                                if (slot.isSubstitution)
                                  s.tr3('Замена', 'Иваз', 'Sub'),
                                if (slot.adHoc)
                                  s.tr3('Вне плана', 'Ғайринақша', 'Extra'),
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: slot.isSubstitution
                                    ? context.warningFg
                                    : context.inkSubtle,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (running) ...[
                                  Icon(Icons.timer_outlined,
                                      size: 11, color: statusFg),
                                  const SizedBox(width: 3),
                                ],
                                Text(
                                  statusText,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: statusFg,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        slot.groupName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        centerName == null
                            ? '${slot.courseName} · ${slot.branchName}'
                            : '$centerName · ${slot.courseName} · ${slot.branchName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.inkSubtle,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Icon(
                  Icons.chevron_right,
                  color: context.inkSubtle,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
