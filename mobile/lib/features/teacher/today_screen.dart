import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../core/geo/haversine.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'lesson_journal_screen.dart';

/// Вкладка «Сегодня»: гео-чек-ин смены (LRN-TCH-010) и расписание занятий преподавателя.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  String? _selectedBranch;
  bool _onlyToday = true;
  bool _shiftBusy = false;
  bool _openingLesson = false;

  // В Mock-режиме можно проверить оба сценария гео-чек-ина (в радиусе 100 м и вне радиуса)
  bool _simulateNearBranch = true;

  BranchPoint? _currentBranch(List<BranchPoint> branches) {
    if (branches.isEmpty) return null;
    if (_selectedBranch != null) {
      final hit = branches.where((b) => b.name == _selectedBranch);
      if (hit.isNotEmpty) return hit.first;
    }
    return branches.first;
  }

  Future<void> _startShift(List<BranchPoint> branches) async {
    final branch = _currentBranch(branches);
    if (branch == null) return;
    setState(() => _shiftBusy = true);
    try {
      double lat;
      double lng;
      if (widget.appState.mode == DataMode.mock) {
        // 0.0002° ≈ 22 м (в радиусе), 0.004° ≈ 445 м (вне радиуса 100 м)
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
    } on ApiException catch (e) {
      if (mounted) _showError(e.message);
    } catch (e) {
      if (mounted) _showError(e.toString());
    } finally {
      if (mounted) setState(() => _shiftBusy = false);
    }
  }

  Future<void> _endShift() async {
    setState(() => _shiftBusy = true);
    try {
      await widget.appState.endShift();
    } catch (e) {
      if (mounted) _showError(e.toString());
    } finally {
      if (mounted) setState(() => _shiftBusy = false);
    }
  }

  Future<void> _openSlot(LessonSlot slot) async {
    if (_openingLesson) return;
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
    } on ApiException catch (e) {
      if (mounted) _showError(e.message);
    } catch (e) {
      if (mounted) _showError(e.toString());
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
                value: chosen.id,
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
    } on ApiException catch (e) {
      if (mounted) _showError(e.message);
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

  String _todayIso() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final branches = widget.appState.branches;
    final shift = widget.appState.activeShift;
    final todayIso = _todayIso();
    final visibleSlots = _onlyToday
        ? widget.appState.slots.where((sl) => sl.date == todayIso).toList()
        : widget.appState.slots;

    return RefreshIndicator(
      onRefresh: widget.appState.refreshTeacherWorkspace,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildShiftCard(s, branches, shift),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.todayLessons,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: LiniyaColors.heading,
                ),
              ),
              Row(
                children: [
                  SegmentedButton<bool>(
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    segments: [
                      ButtonSegment(value: true, label: Text(s.tabToday)),
                      const ButtonSegment(value: false, label: Text('7 дн.')),
                    ],
                    selected: {_onlyToday},
                    onSelectionChanged: (sel) =>
                        setState(() => _onlyToday = sel.first),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (visibleSlots.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(
                      Icons.event_available_outlined,
                      size: 36,
                      color: LiniyaColors.slate300,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.noLessonsToday,
                      style: const TextStyle(color: LiniyaColors.slate500),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: widget.appState.groups.isEmpty
                          ? null
                          : _openAdHocDialog,
                      icon: const Icon(Icons.add),
                      label: Text(s.adHocLesson),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            ...visibleSlots.map((slot) => _buildLessonCard(s, slot)),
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
                  width: 38,
                  height: 38,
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
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: LiniyaColors.heading,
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
                              ? LiniyaColors.emerald700
                              : LiniyaColors.slate500,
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
                  value: activeBranch?.name,
                  decoration: InputDecoration(
                    labelText: s.branchLabel,
                    isDense: true,
                  ),
                  items: branches
                      .map((b) => DropdownMenuItem(
                            value: b.name,
                            child: Text(b.name),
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
                      style: const TextStyle(
                        fontSize: 12,
                        color: LiniyaColors.slate500,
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
                    style: const TextStyle(
                      fontSize: 11,
                      color: LiniyaColors.slate500,
                    ),
                  ),
                ),
            ] else ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Начало: ${shift.startedAt.hour.toString().padLeft(2, '0')}:${shift.startedAt.minute.toString().padLeft(2, '0')}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: LiniyaColors.slate700,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _shiftBusy ? null : _endShift,
                    icon: const Icon(Icons.stop_circle_outlined, size: 18),
                    label: Text(s.endShift),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLessonCard(AppStrings s, LessonSlot slot) {
    final conducted = slot.isConducted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openSlot(slot),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: LiniyaColors.brandSubtle,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${slot.startTime} · ${slot.durationMin} мин',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: LiniyaColors.brandDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      slot.date,
                      style: const TextStyle(
                        fontSize: 12,
                        color: LiniyaColors.slate500,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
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
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            slot.groupName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: LiniyaColors.heading,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${slot.courseName} · ${slot.branchName}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: LiniyaColors.slate500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      color: LiniyaColors.slate500,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
