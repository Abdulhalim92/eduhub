import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/journal/schedule_logic.dart';
import '../../data/models/teaching_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'center_switcher.dart';
import 'lesson_journal_screen.dart';
import 'schedule_lesson_tile.dart';

enum _ScheduleViewMode { agenda, timeline }

/// Расписание преподавателя в формате mobile LMS:
/// переключатель «Список (Agenda) ↔ Таймлайн недели», полоса 7 дней, сводка нагрузки,
/// детекция «окон», коротких переходов между филиалами и накладок по всем центрам.
class ScheduleCalendarScreen extends StatefulWidget {
  const ScheduleCalendarScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<ScheduleCalendarScreen> createState() => _ScheduleCalendarScreenState();
}

class _ScheduleCalendarScreenState extends State<ScheduleCalendarScreen> {
  _ScheduleViewMode _viewMode = _ScheduleViewMode.agenda;
  DateTime _anchor = DateTime.now();
  DateRange? _customRange;
  String? _selectedDayIso;
  int? _centerId; // null = все центры
  String _status = 'all'; // all | planned | conducted
  List<CenterLessonSlot> _items = const [];
  bool _loading = true;
  bool _opening = false;
  Object? _error;
  int _request = 0; // защита от устаревшего ответа при быстрой смене недели

  DateRange get _range => _customRange ?? weekRange(_anchor);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ticket = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = _range;
      final list = await widget.appState.teaching.scheduleAcrossCenters(
        from: r.from,
        to: r.to,
        centerId: _centerId,
        force: true,
      );
      if (!mounted || ticket != _request) return;
      setState(() => _items = list);
    } catch (e) {
      if (!mounted || ticket != _request) return;
      setState(() => _error = e);
    } finally {
      if (mounted && ticket == _request) setState(() => _loading = false);
    }
  }

  void _shiftWeek(int steps) {
    setState(() {
      _customRange = null;
      _selectedDayIso = null;
      _anchor = shiftAnchor(_anchor, month: false, steps: steps);
    });
    _load();
  }

  Future<void> _pickCustomRange() async {
    final r = _range;
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
      initialDateRange: DateTimeRange(start: r.from, end: r.to),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _customRange = (
        from: DateTime(picked.start.year, picked.start.month, picked.start.day),
        to: DateTime(picked.end.year, picked.end.month, picked.end.day),
      );
      _selectedDayIso = null;
    });
    _load();
  }

  String _title() {
    final r = _range;
    String dm(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}';
    return '${dm(r.from)} – ${dm(r.to)}.${r.to.year}';
  }

  Future<void> _open(CenterLessonSlot item) async {
    if (_opening) return;
    final s = L10n.of(context);
    final app = widget.appState;
    final messenger = ScaffoldMessenger.of(context);
    // Смена центра пересобирает оболочку вместе с этим экраном: контроллер
    // вкладок и корневой навигатор берём заранее.
    final shell = TabbedShellScope.maybeOf(context)?.controller;
    final root = Navigator.of(context, rootNavigator: true);
    var switched = false;
    setState(() => _opening = true);
    try {
      if (item.centerId != app.session?.tenantId) {
        await switchCenterWithFeedback(context, app, item.centerId);
        if (app.session?.tenantId != item.centerId) return;
        switched = true;
      }
      final detail = await app.openOrLoadLesson(item.slot);
      final matched = app.groups.where((g) => g.id == item.slot.groupId);
      Widget journal() => LessonJournalScreen(
            appState: app,
            initialDetail: detail,
            groupName: item.slot.groupName,
            courseName: item.slot.courseName,
            gradeScale: matched.isNotEmpty ? matched.first.gradeScale : 5,
          );
      if (switched) {
        // Новая оболочка подключает контроллер в первом кадре; журнал
        // открывается в её вкладке, нижнее меню остаётся видно.
        await WidgetsBinding.instance.endOfFrame;
        final pushed = shell?.push<void>((_) => journal());
        if (pushed != null) {
          await pushed;
        } else {
          await root.push(MaterialPageRoute<void>(builder: (_) => journal()));
        }
        return;
      }
      if (!mounted) return;
      await pushInTab<void>(context, (_) => journal());
      if (mounted) _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  List<CenterLessonSlot> get _statusFiltered => _items.where((i) {
        if (_status == 'planned') return !i.slot.isConducted;
        if (_status == 'conducted') return i.slot.isConducted;
        return true;
      }).toList();

  List<CenterLessonSlot> get _visible {
    final byStatus = _statusFiltered;
    if (_selectedDayIso == null || _viewMode == _ScheduleViewMode.timeline) {
      return byStatus;
    }
    return byStatus.where((i) => i.slot.date == _selectedDayIso).toList();
  }

  String _weekdayShort(AppStrings s, int weekday) {
    return switch (weekday) {
      1 => s.tr3('Пн', 'Дш', 'Mon'),
      2 => s.tr3('Вт', 'Сш', 'Tue'),
      3 => s.tr3('Ср', 'Чш', 'Wed'),
      4 => s.tr3('Чт', 'Пш', 'Thu'),
      5 => s.tr3('Пт', 'Ҷм', 'Fri'),
      6 => s.tr3('Сб', 'Шб', 'Sat'),
      _ => s.tr3('Вс', 'Як', 'Sun'),
    };
  }

  String _daySectionHeader(AppStrings s, String iso) {
    final now = DateTime.now();
    final todayIso = isoDate(now);
    final tomorrowIso = isoDate(now.add(const Duration(days: 1)));
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    final datePart = '${d.day} ${s.monthShort(d.month)}';
    if (iso == todayIso) return '${s.tabToday} · $datePart';
    if (iso == tomorrowIso) {
      return '${s.tr3('Завтра', 'Пагоҳ', 'Tomorrow')} · $datePart';
    }
    return '${_weekdayShort(s, d.weekday)}, $datePart';
  }

  /// Заголовок дня: «Понедельник, 14 декабря»; для неразобранной даты — как есть.
  String _dayHeading(AppStrings s, String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : s.dayHeading(d);
  }

  String _formatDuration(AppStrings s, int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    final hLabel = s.tr3('ч', 'с', 'h');
    final mLabel = s.tr3('мин', 'дақ', 'm');
    if (h == 0) return '$m $mLabel';
    if (m == 0) return '$h $hLabel';
    return '$h $hLabel $m $mLabel';
  }

  Map<String, ({int planned, int conducted})> _dayCounts(
      List<CenterLessonSlot> list) {
    final map = <String, ({int planned, int conducted})>{};
    for (final item in list) {
      final cur = map[item.slot.date] ?? (planned: 0, conducted: 0);
      map[item.slot.date] = item.slot.isConducted
          ? (planned: cur.planned, conducted: cur.conducted + 1)
          : (planned: cur.planned + 1, conducted: cur.conducted);
    }
    return map;
  }

  Widget _buildWeekStrip(
    BuildContext context,
    AppStrings s,
    ColorScheme cs,
    Map<String, ({int planned, int conducted})> counts,
  ) {
    final r = weekRange(_anchor);
    final todayIso = isoDate(DateTime.now());
    final days = [
      for (var i = 0; i < 7; i++) r.from.add(Duration(days: i)),
    ];
    return Row(
      key: const Key('weekStrip'),
      children: [
        for (var i = 0; i < days.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _weekDayCell(
              context: context,
              s: s,
              cs: cs,
              day: days[i],
              todayIso: todayIso,
              counts: counts[isoDate(days[i])],
            ),
          ),
        ],
      ],
    );
  }

  Widget _weekDayCell({
    required BuildContext context,
    required AppStrings s,
    required ColorScheme cs,
    required DateTime day,
    required String todayIso,
    required ({int planned, int conducted})? counts,
  }) {
    final iso = isoDate(day);
    final selected = _selectedDayIso == iso;
    final isToday = iso == todayIso;
    final planned = counts?.planned ?? 0;
    final conducted = counts?.conducted ?? 0;
    final total = planned + conducted;

    final fill =
        selected ? context.accent : Theme.of(context).colorScheme.surface;
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(16),
      elevation: selected || context.isDark ? 0 : 1,
      shadowColor: LiniyaColors.shadowSoft,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('calCell-$iso'),
        onTap: () {
          setState(() {
            _selectedDayIso = selected ? null : iso;
          });
        },
        child: Container(
          height: 62,
          decoration: isToday && !selected
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border:
                      Border.all(color: context.accent.withValues(alpha: 0.45)),
                )
              : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _weekdayShort(s, day.weekday),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? cs.onPrimary.withValues(alpha: 0.85)
                      : context.inkSubtle,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: selected
                      ? cs.onPrimary
                      : (isToday ? context.accent : cs.onSurface),
                  fontFeatures: LiniyaType.tabular,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (planned > 0)
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: selected ? cs.onPrimary : context.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  if (conducted > 0)
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: selected
                            ? cs.onPrimary.withValues(alpha: 0.75)
                            : context.successFg,
                        shape: BoxShape.circle,
                      ),
                    ),
                  if (total == 0) const SizedBox(height: 5),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryStrip(
    BuildContext context,
    AppStrings s,
    ColorScheme cs,
    SchedulePeriodSummary summary,
  ) {
    return Container(
      key: const Key('scheduleWeekSummary'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: context.altSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.hairline),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _summaryMetric(
            icon: Icons.event_note_outlined,
            color: context.accent,
            text: summary.conductedLessons > 0
                ? '${summary.totalLessons} ${s.tr3('ур.', 'др.', 'les.')} (${summary.conductedLessons} ${s.tr3('пров.', 'гуз.', 'done')})'
                : '${summary.totalLessons} ${s.tr3('ур.', 'др.', 'les.')}',
            textColor: cs.onSurface,
          ),
          _summaryMetric(
            icon: Icons.schedule_outlined,
            color: context.inkSubtle,
            text: _formatDuration(s, summary.totalMinutes),
            textColor: context.inkSubtle,
          ),
          if (summary.centersCount > 1)
            _summaryMetric(
              icon: Icons.apartment_outlined,
              color: context.inkSubtle,
              text:
                  '${summary.centersCount} ${s.tr3('центра', 'марказ', 'centers')}',
              textColor: context.inkSubtle,
            ),
          if (summary.overlapsCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: context.dangerBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.warning_amber_rounded,
                      size: 13, color: context.dangerFg),
                  const SizedBox(width: 4),
                  Text(
                    '${summary.overlapsCount} ${s.tr3('накл.', 'барх.', 'overlap')}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: context.dangerFg,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _summaryMetric({
    required IconData icon,
    required Color color,
    required String text,
    required Color textColor,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: textColor,
            fontFeatures: LiniyaType.tabular,
          ),
        ),
      ],
    );
  }

  Widget _buildTransitionBanner(
    BuildContext context,
    AppStrings s,
    SlotTransition tr,
  ) {
    switch (tr.kind) {
      case SlotGapKind.overlap:
        final loc = tr.changesLocation &&
                tr.fromLocation.isNotEmpty &&
                tr.toLocation.isNotEmpty
            ? ' · ${tr.fromLocation} ↔ ${tr.toLocation}'
            : '';
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: context.dangerBg,
              borderRadius: BorderRadius.circular(10),
              border:
                  Border.all(color: context.dangerFg.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded,
                    size: 15, color: context.dangerFg),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${s.tr3('Накладка', 'Бархӯрд', 'Overlap')} ${_formatDuration(s, tr.minutes)}$loc',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: context.dangerFg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case SlotGapKind.shortBreak:
        final route = tr.fromLocation.isNotEmpty && tr.toLocation.isNotEmpty
            ? ' · ${tr.fromLocation} → ${tr.toLocation}'
            : '';
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: context.warningBg,
              borderRadius: BorderRadius.circular(10),
              border:
                  Border.all(color: context.warningFg.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(Icons.directions_walk, size: 15, color: context.warningFg),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${s.tr3('Переход', 'Гузариш', 'Transit')} ${_formatDuration(s, tr.minutes)}$route',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.warningFg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case SlotGapKind.freeWindow:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(child: Divider(color: context.hairline)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: context.altSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.hourglass_empty,
                          size: 12, color: context.inkSubtle),
                      const SizedBox(width: 4),
                      Text(
                        '${s.tr3('Окно', 'Фосила', 'Free')} ${_formatDuration(s, tr.minutes)}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: context.inkSubtle,
                          fontFeatures: LiniyaType.tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(child: Divider(color: context.hairline)),
            ],
          ),
        );
      case SlotGapKind.none:
        return const SizedBox.shrink();
    }
  }

  /// Таймлайн недели (Time-blocking): дни недели × активные часы с цветами центров.
  Widget _buildWeekTimeline(
    BuildContext context,
    AppStrings s,
    ColorScheme cs,
    List<CenterLessonSlot> items,
  ) {
    final r = _range;
    final totalDays =
        (r.to.difference(r.from).inDays + 1).clamp(1, 14); // до 2 недель в сетке
    final days = [
      for (var i = 0; i < totalDays; i++) r.from.add(Duration(days: i)),
    ];

    var minMin = 9 * 60;
    var maxMin = 19 * 60;
    if (items.isNotEmpty) {
      minMin = items
          .map((e) {
            final st = slotStart(e.slot);
            return st.hour * 60 + st.minute;
          })
          .reduce(math.min);
      maxMin = items
          .map((e) {
            final en = slotEnd(e.slot);
            return en.hour * 60 + en.minute;
          })
          .reduce(math.max);
    }
    final minHour = ((minMin ~/ 60) - 1).clamp(6, 20);
    final maxHour = (((maxMin + 59) ~/ 60) + 1).clamp(minHour + 4, 23);
    const hourHeight = 60.0;
    final gridHeight = (maxHour - minHour) * hourHeight;
    const axisWidth = 46.0;

    final byDay = <String, List<CenterLessonSlot>>{};
    for (final item in items) {
      byDay.putIfAbsent(item.slot.date, () => []).add(item);
    }

    final centerPalette = <int, Color>{};
    final paletteSwatches = [
      cs.primary,
      LiniyaColors.accent600,
      const Color(0xFF2563EB),
      const Color(0xFF7C3AED),
      const Color(0xFF0891B2),
    ];
    final orderedCenters = {for (final e in items) e.centerId: e.centerName};
    var ci = 0;
    for (final id in orderedCenters.keys) {
      centerPalette[id] = paletteSwatches[ci % paletteSwatches.length];
      ci++;
    }

    final now = DateTime.now();
    final todayIso = isoDate(now);
    final nowMinutes = now.hour * 60 + now.minute;
    final showNowLine =
        nowMinutes >= minHour * 60 && nowMinutes <= maxHour * 60;

    return Column(
      key: const Key('weekTimeline'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (orderedCenters.length > 1) ...[
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              for (final entry in orderedCenters.entries)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: centerPalette[entry.key],
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      entry.value,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: context.inkSubtle,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        DecoratedBox(
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.hairline),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final usable = constraints.maxWidth - axisWidth;
                final colWidth = math.max(96.0, usable / days.length);
                final gridWidth = colWidth * days.length;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Левая ось времени
                    SizedBox(
                      width: axisWidth,
                      child: Column(
                        children: [
                          Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: context.altSurface,
                              border: Border(
                                bottom: BorderSide(color: context.hairline),
                                right: BorderSide(color: context.hairline),
                              ),
                            ),
                          ),
                          SizedBox(
                            height: gridHeight,
                            child: Stack(
                              children: [
                                for (var h = minHour; h < maxHour; h++)
                                  Positioned(
                                    top: (h - minHour) * hourHeight + 4,
                                    right: 6,
                                    child: Text(
                                      '${h.toString().padLeft(2, '0')}:00',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: context.inkSubtle,
                                        fontFeatures: LiniyaType.tabular,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Прокручиваемые столбцы дней
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: gridWidth,
                          child: Column(
                            children: [
                              // Шапка дней
                              SizedBox(
                                height: 44,
                                child: Row(
                                  children: [
                                    for (final d in days)
                                      Container(
                                        width: colWidth,
                                        decoration: BoxDecoration(
                                          color: isoDate(d) == todayIso
                                              ? context.infoBg
                                              : context.altSurface,
                                          border: Border(
                                            bottom: BorderSide(
                                                color: context.hairline),
                                            right: BorderSide(
                                                color: context.hairline),
                                          ),
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              _weekdayShort(s, d.weekday),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w600,
                                                color: isoDate(d) == todayIso
                                                    ? context.accent
                                                    : context.inkSubtle,
                                              ),
                                            ),
                                            Text(
                                              '${d.day} ${s.monthShort(d.month)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight:
                                                    isoDate(d) == todayIso
                                                        ? FontWeight.w800
                                                        : FontWeight.w700,
                                                color: isoDate(d) == todayIso
                                                    ? context.accent
                                                    : cs.onSurface,
                                                fontFeatures:
                                                    LiniyaType.tabular,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              // Сетка слотов
                              SizedBox(
                                height: gridHeight,
                                child: Row(
                                  children: [
                                    for (final d in days)
                                      _buildTimelineDayColumn(
                                        context: context,
                                        s: s,
                                        cs: cs,
                                        dayIso: isoDate(d),
                                        isToday: isoDate(d) == todayIso,
                                        colWidth: colWidth,
                                        gridHeight: gridHeight,
                                        minHour: minHour,
                                        maxHour: maxHour,
                                        hourHeight: hourHeight,
                                        showNowLine: showNowLine,
                                        nowMinutes: nowMinutes,
                                        dayItems: byDay[isoDate(d)] ?? const [],
                                        centerPalette: centerPalette,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTimelineDayColumn({
    required BuildContext context,
    required AppStrings s,
    required ColorScheme cs,
    required String dayIso,
    required bool isToday,
    required double colWidth,
    required double gridHeight,
    required int minHour,
    required int maxHour,
    required double hourHeight,
    required bool showNowLine,
    required int nowMinutes,
    required List<CenterLessonSlot> dayItems,
    required Map<int, Color> centerPalette,
  }) {
    final placed = _assignLanes(dayItems);

    return Container(
      width: colWidth,
      height: gridHeight,
      decoration: BoxDecoration(
        color: isToday ? cs.primary.withValues(alpha: 0.03) : null,
        border: Border(right: BorderSide(color: context.hairline)),
      ),
      child: Stack(
        children: [
          for (var h = minHour + 1; h < maxHour; h++)
            Positioned(
              top: (h - minHour) * hourHeight,
              left: 0,
              right: 0,
              child: Divider(height: 1, thickness: 1, color: context.hairline),
            ),
          if (isToday && showNowLine)
            Positioned(
              top: (nowMinutes - minHour * 60) * hourHeight / 60.0,
              left: 0,
              right: 0,
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: context.dangerFg,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Expanded(
                    child: Container(height: 1.5, color: context.dangerFg),
                  ),
                ],
              ),
            ),
          for (final p in placed)
            () {
              final st = slotStart(p.item.slot);
              final startOffsetMin = st.hour * 60 + st.minute - minHour * 60;
              final top = math.max(0.0, startOffsetMin * hourHeight / 60.0);
              final height = math.max(
                38.0,
                p.item.slot.durationMin * hourHeight / 60.0 - 2,
              );
              final laneWidth = (colWidth - 6) / p.laneCount;
              final left = 3.0 + p.lane * laneWidth;
              final color =
                  centerPalette[p.item.centerId] ?? cs.primary;
              final conducted = p.item.slot.isConducted;
              final running = p.item.slot.isInProgress;
              final endStr =
                  slotEndTime(p.item.slot.startTime, p.item.slot.durationMin);

              return Positioned(
                top: top,
                left: left,
                width: math.max(32.0, laneWidth - 2),
                height: height,
                child: Material(
                  color: conducted
                      ? context.successBg
                      : (running
                          ? context.infoBg
                          : color.withValues(alpha: 0.12)),
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: Key(
                        'timelineSlot-${p.item.centerId}-${p.item.slot.groupId}-${p.item.slot.date}-${p.item.slot.startTime}'),
                    onTap: () => _open(p.item),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: running
                              ? context.accent
                              : (p.laneCount > 1
                                  ? context.dangerFg.withValues(alpha: 0.65)
                                  : color.withValues(alpha: 0.45)),
                          width: running ? 1.5 : 1,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            endStr.isEmpty
                                ? p.item.slot.startTime
                                : '${p.item.slot.startTime}–$endStr',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: conducted ? context.successFg : color,
                              fontFeatures: LiniyaType.tabular,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Flexible(
                            child: Text(
                              p.item.slot.groupName,
                              maxLines: height >= 64 ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: cs.onSurface,
                                height: 1.15,
                              ),
                            ),
                          ),
                          if (height >= 64) ...[
                            const SizedBox(height: 1),
                            Text(
                              p.item.slot.branchName.isNotEmpty
                                  ? p.item.slot.branchName
                                  : p.item.centerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                color: context.inkSubtle,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }(),
        ],
      ),
    );
  }

  /// Раскладывает пересекающиеся по времени слоты одного дня по колонкам,
  /// чтобы ни один блок не перекрывал другой на таймлайне.
  List<({CenterLessonSlot item, int lane, int laneCount})> _assignLanes(
      List<CenterLessonSlot> dayItems) {
    if (dayItems.isEmpty) return const [];
    final sorted = [...dayItems]
      ..sort((a, b) => a.slot.startTime.compareTo(b.slot.startTime));
    final result = <({CenterLessonSlot item, int lane, int laneCount})>[];

    var group = <CenterLessonSlot>[];
    DateTime? groupEnd;

    void flushGroup() {
      if (group.isEmpty) return;
      final laneEnds = <DateTime>[];
      final assigned = <({CenterLessonSlot item, int lane})>[];
      for (final it in group) {
        final st = slotStart(it.slot);
        final en = slotEnd(it.slot);
        var placedLane = -1;
        for (var l = 0; l < laneEnds.length; l++) {
          if (!st.isBefore(laneEnds[l])) {
            placedLane = l;
            laneEnds[l] = en;
            break;
          }
        }
        if (placedLane == -1) {
          placedLane = laneEnds.length;
          laneEnds.add(en);
        }
        assigned.add((item: it, lane: placedLane));
      }
      final count = laneEnds.length;
      for (final a in assigned) {
        result.add((item: a.item, lane: a.lane, laneCount: count));
      }
      group = [];
      groupEnd = null;
    }

    for (final it in sorted) {
      final st = slotStart(it.slot);
      final en = slotEnd(it.slot);
      if (group.isEmpty || (groupEnd != null && st.isBefore(groupEnd!))) {
        group.add(it);
        if (groupEnd == null || en.isAfter(groupEnd!)) {
          groupEnd = en;
        }
      } else {
        flushGroup();
        group.add(it);
        groupEnd = en;
      }
    }
    flushGroup();
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final centers = widget.appState.centersForRole('teacher');
    final counts = _dayCounts(_statusFiltered);
    final visible = _visible;
    final summary = summarizeCenterSchedule(visible);

    final dayTotals = <String, ({int count, int minutes})>{};
    for (final item in visible) {
      final cur = dayTotals[item.slot.date] ?? (count: 0, minutes: 0);
      dayTotals[item.slot.date] = (
        count: cur.count + 1,
        minutes: cur.minutes + item.slot.durationMin,
      );
    }

    final range = _range;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.calendarTitle,
            subtitle: _customRange != null
                ? _title()
                : s.scheduleWeekSubtitle(range.from, range.to),
            onBack: () => Navigator.of(context).maybePop(),
            actions: [
              LiniyaHeaderButton(
                key: const Key('periodCustomRange'),
                icon: Icons.date_range_outlined,
                semanticLabel: s.schedulePeriodTab,
                onPressed: _pickCustomRange,
              ),
            ],
            extra: LiniyaSegmentTabs(
              key: const Key('scheduleViewMode'),
              labels: [
                s.tr3('Список', 'Рӯйхат', 'Agenda'),
                s.tr3('Таймлайн', 'Ҷадвал', 'Timeline'),
              ],
              selected: _viewMode == _ScheduleViewMode.agenda ? 0 : 1,
              onChanged: (i) => setState(() => _viewMode = i == 0
                  ? _ScheduleViewMode.agenda
                  : _ScheduleViewMode.timeline),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton(
                        key: const Key('periodPrev'),
                        onPressed: () => _shiftWeek(-1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            _title(),
                            key: const Key('periodTitle'),
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: LiniyaType.tabular,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('periodNext'),
                        onPressed: () => _shiftWeek(1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                      TextButton(
                        key: const Key('periodToday'),
                        onPressed: () {
                          setState(() {
                            _anchor = DateTime.now();
                            _customRange = null;
                            _selectedDayIso = null;
                          });
                          _load();
                        },
                        child: Text(s.tabToday),
                      ),
                    ],
                  ),
                  if (!_loading &&
                      _error == null &&
                      _customRange == null &&
                      _viewMode == _ScheduleViewMode.agenda) ...[
                    const SizedBox(height: 4),
                    _buildWeekStrip(context, s, cs, counts),
                  ],
                  if (_customRange != null) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: context.infoBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.date_range_outlined,
                              size: 16, color: context.infoFg),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${s.schedulePeriodTab}: ${_title()}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: context.infoFg,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              setState(() => _customRange = null);
                              _load();
                            },
                            style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact),
                            child: Text(s.resetFilters),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (!_loading && _error == null && visible.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _buildSummaryStrip(context, s, cs, summary),
                  ],
                  if (centers.length > 1) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int?>(
                      key: const Key('centerFilter'),
                      initialValue: _centerId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.apartment_outlined),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem<int?>(
                            value: null, child: Text(s.allMyCenters)),
                        for (final c in centers)
                          DropdownMenuItem<int?>(
                            value: c.tenantId,
                            child: Text(c.tenantName,
                                overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        setState(() => _centerId = v);
                        _load();
                      },
                    ),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final f in const ['all', 'planned', 'conducted'])
                        LiniyaPillChip(
                          key: Key('status-$f'),
                          label: f == 'all'
                              ? s.all
                              : f == 'planned'
                                  ? s.statusPlanned
                                  : s.statusConducted,
                          selected: _status == f,
                          onTap: () => setState(() => _status = f),
                        ),
                      if (_selectedDayIso != null &&
                          _viewMode == _ScheduleViewMode.agenda)
                        ActionChip(
                          key: const Key('clearSelectedDay'),
                          avatar: const Icon(Icons.close, size: 15),
                          label: Text(_daySectionHeader(s, _selectedDayIso!)),
                          onPressed: () =>
                              setState(() => _selectedDayIso = null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_error != null)
                    Column(
                      children: [
                        Text(formatUserError(_error!, s),
                            style: TextStyle(color: context.dangerFg)),
                        TextButton(onPressed: _load, child: Text(s.retry)),
                      ],
                    )
                  else if (visible.isEmpty)
                    EmptyStateIllustration(
                      title: s.calendarTitle,
                      subtitle: s.calendarEmpty,
                    )
                  else if (_viewMode == _ScheduleViewMode.timeline)
                    _buildWeekTimeline(context, s, cs, visible)
                  else
                    PaginatedSection<CenterLessonSlot>(
                      items: visible,
                      resetKey:
                          '${_viewMode.name}|${_range.from}|${_range.to}|$_centerId|$_status|$_selectedDayIso',
                      itemBuilder: (context, item, i) {
                        final sameDayAsPrev =
                            i > 0 && visible[i - 1].slot.date == item.slot.date;
                        final showHeader = !sameDayAsPrev;
                        final dayInfo = dayTotals[item.slot.date];
                        final transition = sameDayAsPrev
                            ? analyzeCenterSlotGap(visible[i - 1], item)
                            : SlotTransition.none;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (showHeader)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _dayHeading(s, item.slot.date),
                                        key: Key('day-${item.slot.date}'),
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          color: context.ink,
                                        ),
                                      ),
                                    ),
                                    if (dayInfo != null)
                                      Text(
                                        s.scheduleLessonsCount(dayInfo.count),
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: context.inkSubtle,
                                          fontFeatures: LiniyaType.tabular,
                                        ),
                                      ),
                                  ],
                                ),
                              )
                            else if (transition.kind != SlotGapKind.none)
                              _buildTransitionBanner(context, s, transition),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: ScheduleLessonTile(
                                slot: item.slot,
                                onTap: () => _open(item),
                                centerName:
                                    centers.length > 1 ? item.centerName : null,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  if (!_loading && _error == null && visible.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      s.scheduleFooter,
                      key: const Key('scheduleFooter'),
                      style: TextStyle(
                          fontSize: 12, height: 1.4, color: context.inkSubtle),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
