import 'dart:async';

import 'package:flutter/material.dart';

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
      final matched =
          widget.appState.groups.where((g) => g.id == slot.groupId);
      final group = matched.isNotEmpty ? matched.first : null;
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LessonJournalScreen(
            appState: widget.appState,
            initialDetail: detail,
            groupName: slot.groupName,
            courseName: slot.courseName,
            gradeScale: group?.gradeScale ?? 5,
          ),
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
                    .map((g) => DropdownMenuItem(value: g.id, child: Text(g.name)))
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
                style: const TextStyle(fontSize: 12, color: LiniyaColors.slate500),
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
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LessonJournalScreen(
            appState: widget.appState,
            initialDetail: detail,
            groupName: chosen.name,
            courseName: chosen.course,
            gradeScale: chosen.gradeScale,
          ),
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
        content: Text(msg),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
    final totalEarnedDirams = widget.appState.accruals
        .fold<int>(0, (sum, a) => sum + a.amountDirams);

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
          HeroImageBanner(
            imageAsset: LiniyaAssets.bgAbstract,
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
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Дата: $todayIso · Групп в работе: ${widget.appState.groups.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: LiniyaColors.slate200,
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
                          color: LiniyaColors.emerald600,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.timer_outlined,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            _ShiftDurationText(
                              startedAt: shift.startedAt,
                              style: const TextStyle(
                                color: Colors.white,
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
                    const SizedBox(width: 8),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.check_circle_outline,
                        value: '$conductedCount',
                        label: 'Проведено',
                        accent: const Color(0xFF99F6E4),
                      ),
                    ),
                    const SizedBox(width: 8),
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
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: LiniyaColors.slate200,
                              ),
                            ),
                            Text(
                              '${(pct * 100).round()}%',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: LiniyaColors.emerald100,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 5,
                            backgroundColor: Colors.white.withValues(alpha: 0.2),
                            color: LiniyaColors.emerald100,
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
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.18),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 42),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.3),
                        ),
                      ),
                    ),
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
                color: LiniyaColors.amber50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: LiniyaColors.amber200),
              ),
              child: const Row(
                children: [
                  Icon(Icons.schedule, color: LiniyaColors.amber700),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Смена активна более 10 часов — не забудьте завершить её после окончания занятий.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: LiniyaColors.amber700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          _buildShiftCard(s, cs, isDark, branches, shift),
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
            ...visibleSlots.map((slot) => _buildLessonCard(s, cs, isDark, slot)),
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
    bool isDark,
    List<BranchPoint> branches,
    TeacherShift? shift,
  ) {
    final activeBranch = _currentBranch(branches);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: shift != null
                        ? LiniyaColors.emerald100
                        : LiniyaColors.brandSubtle,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    shift != null
                        ? Icons.where_to_vote_rounded
                        : Icons.location_on_outlined,
                    color: shift != null
                        ? LiniyaColors.emerald700
                        : LiniyaColors.brandDark,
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
                            : s.shiftNotStarted,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: shift != null
                              ? LiniyaColors.emerald600
                              : (isDark
                                  ? LiniyaColors.darkSubtext
                                  : LiniyaColors.slate500),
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
                      color: LiniyaColors.emerald50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'GPS OK',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: LiniyaColors.emerald700,
                      ),
                    ),
                  ),
              ],
            ),
            if (shift == null) ...[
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
                  const Icon(
                    Icons.radar_outlined,
                    size: 16,
                    color: LiniyaColors.slate500,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      s.geoRadiusNote,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? LiniyaColors.darkSubtext
                            : LiniyaColors.slate500,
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
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: (_shiftBusy || activeBranch == null)
                    ? null
                    : () => _startShift(branches),
                style: ElevatedButton.styleFrom(
                  backgroundColor: LiniyaColors.emerald600,
                ),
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
              if (activeBranch != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Радиус контроля: ${kShiftRadiusMeters.toInt()} м от ${activeBranch.address}',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? LiniyaColors.darkSubtext
                          : LiniyaColors.slate500,
                    ),
                  ),
                ),
            ] else ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: LiniyaColors.emerald50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: LiniyaColors.emerald100),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Начало: ${shift.startedAt.hour.toString().padLeft(2, '0')}:${shift.startedAt.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: LiniyaColors.emerald800,
                          ),
                        ),
                        _ShiftDurationText(
                          startedAt: shift.startedAt,
                          prefix: 'Идёт: ',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: LiniyaColors.emerald800,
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
      AppStrings s, ColorScheme cs, bool isDark, LessonSlot slot) {
    final conducted = slot.isConducted;
    final cover = LiniyaAssets.coverForCourse('${slot.courseName} ${slot.groupName}');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openSlot(slot),
          child: Row(
            children: [
              SizedBox(
                width: 82,
                height: 102,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      cover,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          Container(color: LiniyaColors.brandSubtle),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.15),
                            Colors.black.withValues(alpha: 0.55),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 6,
                      right: 6,
                      bottom: 6,
                      child: Text(
                        slot.startTime,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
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
                                color: isDark
                                    ? LiniyaColors.darkSubtext
                                    : LiniyaColors.slate500,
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
                                  ? LiniyaColors.emerald50
                                  : LiniyaColors.amber50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              conducted ? s.statusConducted : s.statusPlanned,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: conducted
                                    ? LiniyaColors.emerald700
                                    : LiniyaColors.amber700,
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
                          color: isDark
                              ? LiniyaColors.darkSubtext
                              : LiniyaColors.slate500,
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
                  color:
                      isDark ? LiniyaColors.darkSubtext : LiniyaColors.slate500,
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
