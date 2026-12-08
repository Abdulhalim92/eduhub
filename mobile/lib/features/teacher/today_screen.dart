import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/design/paginated_list.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/geo/haversine.dart';
import '../../core/money/dirams.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'lesson_journal_screen.dart';

/// Вкладка «Сегодня»: Hero-сводка дня, гео-чек-ин смены с изолированным таймером (LRN-TCH-010) и расписание занятий.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  String? _selectedBranch;
  late String? _selectedDayIso; // null = все 7 дней
  String _statusFilter = 'all'; // all | planned | conducted
  bool _shiftBusy = false;
  bool _openingLesson = false;
  bool _simulateNearBranch = true;
  bool _shiftExpanded = false;

  @override
  void initState() {
    super.initState();
    _selectedDayIso = _todayIso();
  }

  BranchPoint? _currentBranch(List<BranchPoint> branches) {
    if (branches.isEmpty) return null;
    if (_selectedBranch != null) {
      final hit = branches.where((b) => b.name == _selectedBranch);
      if (hit.isNotEmpty) return hit.first;
    }
    return branches.first;
  }

  Future<void> _startShift(List<BranchPoint> branches) async {
    final s = L10n.of(context);
    final branch = _currentBranch(branches);
    if (branch == null) return;
    setState(() => _shiftBusy = true);
    try {
      double lat;
      double lng;
      if (widget.appState.mode == DataMode.mock) {
        lat = branch.lat + (_simulateNearBranch ? 0.0002 : 0.004);
        lng = branch.lng;
      } else {
        final pos = await widget.appState.resolveDeviceLocation();
        lat = pos.lat;
        lng = pos.lng;
      }
      await widget.appState.startShift(
        branch: branch.name,
        lat: lat,
        lng: lng,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Смена открыта: ${branch.name}')),
        );
      }
    } catch (e) {
      if (mounted) _showError(formatUserError(e, s));
    } finally {
      if (mounted) setState(() => _shiftBusy = false);
    }
  }

  Future<void> _endShift() async {
    final s = L10n.of(context);
    setState(() => _shiftBusy = true);
    try {
      await widget.appState.endShift();
    } catch (e) {
      if (mounted) _showError(formatUserError(e, s));
    } finally {
      if (mounted) setState(() => _shiftBusy = false);
    }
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

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final sess = widget.appState.session;
    final branches = widget.appState.branches;
    final shift = widget.appState.activeShift;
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
    final nextPlanned = todayAll.where((sl) => !sl.isConducted).isNotEmpty
        ? todayAll.firstWhere((sl) => !sl.isConducted)
        : (widget.appState.slots.where((sl) => !sl.isConducted).isNotEmpty
            ? widget.appState.slots.firstWhere((sl) => !sl.isConducted)
            : null);

    final conductedCount =
        widget.appState.slots.where((sl) => sl.isConducted).length;
    final totalEarnedDirams =
        widget.appState.accruals.fold<int>(0, (sum, a) => sum + a.amountDirams);

    final longShift = shift != null &&
        DateTime.now().difference(shift.startedAt).inHours >= 10;

    final now = DateTime.now();
    final dayButtons = List.generate(7, (idx) {
      final d = now.add(Duration(days: idx));
      final iso = _isoFor(d);
      final label = idx == 0
          ? s.tabToday
          : (idx == 1 ? 'Завтра' : '${_weekdayShort(d.weekday)} ${d.day}');
      return (iso: iso, label: label);
    });

    return RefreshIndicator(
      onRefresh: widget.appState.refreshTeacherWorkspace,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SummaryPanel(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Здравствуйте, ${sess?.name ?? 'преподаватель'}',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: context.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Дата: $todayIso · Групп в работе: ${widget.appState.groups.length}',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.inkSubtle,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (shift != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: context.successBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 14,
                              color: context.successFg,
                            ),
                            const SizedBox(width: 4),
                            _ShiftDurationText(
                              startedAt: shift.startedAt,
                              style: TextStyle(
                                color: context.successFg,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.today_outlined,
                        value: '${todayAll.length}',
                        label: 'Сегодня уроков',
                      ),
                    ),
                    const SizedBox.shrink(),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.check_circle_outline,
                        value: '$conductedCount',
                        label: 'Проведено',
                      ),
                    ),
                    const SizedBox.shrink(),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.payments_outlined,
                        value: Dirams.format(
                          totalEarnedDirams,
                          currencyLabel: s.somoniShort,
                        ),
                        label: 'Ведомость',
                      ),
                    ),
                  ],
                ),
                if (todayAll.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Builder(builder: (_) {
                    final todayDone =
                        todayAll.where((sl) => sl.isConducted).length;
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
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: context.inkSubtle,
                              ),
                            ),
                            Text(
                              '${(pct * 100).round()}%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: context.accent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(LiniyaRadii.pill),
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 5,
                            backgroundColor: context.hairline,
                            color: context.accent,
                          ),
                        ),
                      ],
                    );
                  }),
                ],
                if (nextPlanned != null) ...[
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed:
                        _openingLesson ? null : () => _openSlot(nextPlanned),
                    icon: const Icon(Icons.play_lesson_outlined, size: 18),
                    label: Text(
                      'Ближайший урок: ${nextPlanned.groupName} (${nextPlanned.startTime})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (longShift) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.warningBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: context.warningFg.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule, color: context.warningFg),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Смена активна более 10 часов — не забудьте завершить её после окончания занятий.',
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
          ],
          const SizedBox(height: 14),
          _buildShiftCard(s, cs, branches, shift),
          const SizedBox(height: 16),
          Text(
            s.todayLessons,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('7 дн.'),
                    selected: _selectedDayIso == null,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _selectedDayIso = null),
                  ),
                ),
                ...dayButtons.map(
                  (d) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(d.label),
                      selected: _selectedDayIso == d.iso,
                      showCheckmark: false,
                      onSelected: (_) =>
                          setState(() => _selectedDayIso = d.iso),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: Text('Все (${periodSlots.length})'),
                selected: _statusFilter == 'all',
                onSelected: (_) => setState(() => _statusFilter = 'all'),
              ),
              FilterChip(
                label: Text(s.statusPlanned),
                selected: _statusFilter == 'planned',
                onSelected: (_) => setState(() => _statusFilter = 'planned'),
              ),
              FilterChip(
                label: Text(s.statusConducted),
                selected: _statusFilter == 'conducted',
                onSelected: (_) => setState(() => _statusFilter = 'conducted'),
              ),
            ],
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
                  _buildLessonCard(s, cs, slot),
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

  Widget _buildShiftCard(
    AppStrings s,
    ColorScheme cs,
    List<BranchPoint> branches,
    TeacherShift? shift,
  ) {
    final activeBranch = _currentBranch(branches);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: shift != null ? context.successBg : context.infoBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    shift != null
                        ? Icons.where_to_vote_rounded
                        : Icons.location_on_outlined,
                    color: shift != null ? context.successFg : context.infoFg,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.shiftTitle,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        shift != null
                            ? '${s.shiftActive} · ${shift.branch}'
                            : (activeBranch != null
                                ? '${s.shiftNotStarted} · ${activeBranch.name}'
                                : s.shiftNotStarted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: shift != null
                              ? context.successFg
                              : context.inkSubtle,
                        ),
                      ),
                    ],
                  ),
                ),
                if (shift != null && shift.geoChecked)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: context.successBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'GPS OK',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: context.successFg,
                      ),
                    ),
                  )
                else if (shift == null &&
                    (branches.isNotEmpty ||
                        widget.appState.mode == DataMode.mock))
                  TextButton(
                    key: const Key('shift-settings-toggle'),
                    onPressed: () =>
                        setState(() => _shiftExpanded = !_shiftExpanded),
                    child: Text(
                      _shiftExpanded
                          ? s.tr3('Свернуть', 'Пинҳон', 'Hide')
                          : s.tr3('Филиал / GPS', 'Филиал / GPS', 'Branch / GPS'),
                    ),
                  ),
              ],
            ),
            if (shift == null) ...[
              if (_shiftExpanded) ...[
                const SizedBox(height: 12),
                if (branches.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: activeBranch?.name,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: s.branchLabel,
                      isDense: true,
                    ),
                    items: branches
                        .map((b) => DropdownMenuItem(
                              value: b.name,
                              child: Text(
                                b.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (val) => setState(() => _selectedBranch = val),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.radar_outlined,
                      size: 16,
                      color: context.inkSubtle,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        s.geoRadiusNote,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.inkSubtle,
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.appState.mode == DataMode.mock &&
                    activeBranch != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Демо GPS: 22 м (в зоне)'),
                        selected: _simulateNearBranch,
                        onSelected: (_) =>
                            setState(() => _simulateNearBranch = true),
                      ),
                      ChoiceChip(
                        label: const Text('Демо GPS: 445 м (вне зоны)'),
                        selected: !_simulateNearBranch,
                        onSelected: (_) =>
                            setState(() => _simulateNearBranch = false),
                      ),
                    ],
                  ),
                ],
                if (activeBranch != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Радиус контроля: ${kShiftRadiusMeters.toInt()} м от ${activeBranch.address}',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.inkSubtle,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: (_shiftBusy || activeBranch == null)
                    ? null
                    : () => _startShift(branches),
                icon: _shiftBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.play_arrow_rounded),
                label: Text(s.startShift),
              ),
            ] else ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.successBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: context.successFg.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Начало: ${shift.startedAt.hour.toString().padLeft(2, '0')}:${shift.startedAt.minute.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.successFg,
                          ),
                        ),
                        _ShiftDurationText(
                          startedAt: shift.startedAt,
                          prefix: 'Идёт: ',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: context.successFg,
                          ),
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      onPressed: _shiftBusy ? null : _endShift,
                      icon: const Icon(Icons.stop_circle_outlined, size: 18),
                      label: Text(s.endShift),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLessonCard(
      AppStrings s, ColorScheme cs, LessonSlot slot) {
    final conducted = slot.isConducted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openSlot(slot),
          child: Row(
            children: [
              SizedBox(
                width: 76,
                child: Center(
                  child: Text(
                    slot.startTime,
                    style: TextStyle(
                      color: context.accent,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      fontFeatures: LiniyaType.tabular,
                    ),
                  ),
                ),
              ),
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
                              '${slot.date} · ${slot.durationMin} мин',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: context.inkSubtle,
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
                              color: conducted
                                  ? context.successBg
                                  : context.warningBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              conducted ? s.statusConducted : s.statusPlanned,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: conducted
                                    ? context.successFg
                                    : context.warningFg,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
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
                        '${slot.courseName} · ${slot.branchName}',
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
    );
  }
}

/// Изолированный 1-секундный таймер смены, не вызывающий rebuild всего TodayScreen.
class _ShiftDurationText extends StatefulWidget {
  const _ShiftDurationText({
    required this.startedAt,
    this.prefix = '',
    this.style,
  });

  final DateTime startedAt;
  final String prefix;
  final TextStyle? style;

  @override
  State<_ShiftDurationText> createState() => _ShiftDurationTextState();
}

class _ShiftDurationTextState extends State<_ShiftDurationText> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _format() {
    final diff = _now.difference(widget.startedAt);
    final secs = diff.inSeconds < 0 ? 0 : diff.inSeconds;
    final h = (secs ~/ 3600).toString().padLeft(2, '0');
    final m = ((secs % 3600) ~/ 60).toString().padLeft(2, '0');
    final sc = (secs % 60).toString().padLeft(2, '0');
    return '${widget.prefix}$h:$m:$sc';
  }

  @override
  Widget build(BuildContext context) {
    return Text(_format(), style: widget.style);
  }
}
