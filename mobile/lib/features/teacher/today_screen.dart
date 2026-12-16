import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/journal/schedule_logic.dart';
import '../../core/journal/today_summary.dart';
import '../../core/money/dirams.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import '../shared/staff_invitations_screen.dart';
import 'lesson_journal_screen.dart';
import 'review_queue_screen.dart';
import 'salary_income_screen.dart';
import 'teacher_tabs.dart';
import 'schedule_calendar_screen.dart';
import 'substitution_info_screen.dart';
import 'teacher_header_parts.dart';
import 'today_guide_sheet.dart';
import 'today_widgets.dart';

export '../../core/journal/schedule_logic.dart' show slotEndTime;

/// Вкладка «Мой день»: герой «Следующий урок», плитки дня, блок «Требует
/// внимания» и таймлайн сегодняшних уроков (эскиз Today).
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.appState, this.shell});

  final AppState appState;
  final TabbedShellController? shell;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  bool _openingLesson = false;
  int _pendingReviews = 0;

  @override
  void initState() {
    super.initState();
    _loadPendingReviewsCount();
  }

  Future<void> _loadPendingReviewsCount() async {
    try {
      final list = await widget.appState.listPendingReviews();
      if (mounted) setState(() => _pendingReviews = list.length);
    } catch (_) {
      // Очередь проверки недоступна для центра или офлайн: счётчик просто скрыт.
    }
  }

  Future<void> _refresh() async {
    await widget.appState.refreshTeacherWorkspace();
    await _loadPendingReviewsCount();
  }

  /// Плитка «начислено» ведёт на вкладку «Доходы»; без оболочки (тесты) —
  /// открывает ведомость поверх текущего экрана.
  void _openIncome() {
    final shell = widget.shell;
    if (shell != null) {
      shell.goTo(kTeacherTabIncome);
    } else {
      pushInTab<void>(
        context,
        (_) => SalaryIncomeScreen(appState: widget.appState),
      );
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
      // Журнал открывается в навигаторе вкладки: нижнее меню остаётся.
      await pushInTab<void>(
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
    final todayStr = isoDate(DateTime.now());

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
      await pushInTab<void>(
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
        content: Text(msg, style: const TextStyle(color: LiniyaColors.surface)),
        backgroundColor: LiniyaColors.red700,
      ),
    );
  }

  void _openSubstitution(LessonSlot slot) {
    pushInTab<void>(
      context,
      (_) => SubstitutionInfoScreen(
        slot: slot,
        onOpenJournal: () {
          Navigator.of(context).pop();
          _openSlot(slot);
        },
      ),
    );
  }

  /// Подпись «когда» для героя: «через 25 мин» сегодня, иначе «Завтра, 10:00».
  String _whenLabel(AppStrings s, LessonSlot slot, DateTime now) {
    if (slot.date == isoDate(now)) {
      final minutes = slotStart(slot).difference(now).inMinutes;
      return s.lessonStartsIn(minutes);
    }
    return '${formatSlotDateLabel(s, slot.date)}, ${slot.startTime}';
  }

  /// Подпись строки таймлайна: ученики и филиал. Деньги здесь не показываются.
  String _timelineSubtitle(AppStrings s, LessonSlot slot) {
    final matched = widget.appState.groups.where((g) => g.id == slot.groupId);
    final students = matched.isEmpty
        ? 0
        : (matched.first.membersCount > 0
            ? matched.first.membersCount
            : matched.first.students.length);
    return [
      if (slot.isSubstitution) s.substitutionLabel,
      if (students > 0) s.studentsCount(students),
      if (slot.branchName.isNotEmpty) slot.branchName,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final app = widget.appState;
    final now = DateTime.now();
    final sum = buildTodaySummary(
      slots: app.slots,
      groups: app.groups,
      accruals: app.accruals,
      now: now,
    );
    final heroSlot = sum.running ?? sum.next;
    final pendingInv = app.pendingStaffInvitationsCount;
    final hasAttention =
        sum.unmarked.isNotEmpty || _pendingReviews > 0 || pendingInv > 0;
    final firstLoad = app.isLoadingTeacherData && app.slots.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiniyaMintHeader(
          title: s.tabMyDay,
          subtitleWidget: TeacherCenterSubtitle(
            appState: app,
            prefix:
                '${s.weekdayShort(now.weekday)}, ${now.day} ${s.monthShort(now.month)}',
          ),
          actions: [TeacherHeaderActions(appState: app, shell: widget.shell)],
        ),
        Expanded(
          child: firstLoad
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    children: [
                      if (heroSlot != null)
                        _hero(s, app, heroSlot, now,
                            running: sum.running != null)
                      else
                        _noLessonHero(s),
                      const SizedBox(height: 14),
                      _tiles(s, sum, now),
                      if (hasAttention) ...[
                        const SizedBox(height: 18),
                        _attention(s, sum, pendingInv),
                      ],
                      const SizedBox(height: 18),
                      _timeline(s, sum, now),
                      const SizedBox(height: 8),
                      if (app.groups.isNotEmpty)
                        OutlinedButton.icon(
                          key: const Key('todayAdHocTile'),
                          onPressed: _openAdHocDialog,
                          icon: const Icon(Icons.add),
                          label: Text(s.adHocLesson),
                        ),
                      TextButton.icon(
                        key: const Key('teacherQuickGuide'),
                        onPressed: () => showTeacherQuickGuide(context, s),
                        icon: const Icon(Icons.help_outline, size: 18),
                        label: Text(s.guideLink),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _hero(AppStrings s, AppState app, LessonSlot slot, DateTime now,
      {required bool running}) {
    final matched = app.groups.where((g) => g.id == slot.groupId);
    final group = matched.isNotEmpty ? matched.first : null;
    final names = <String>[
      for (final st in group?.students ?? const <GroupStudent>[]) st.name,
    ];
    final count = group == null
        ? 0
        : (group.membersCount > 0 ? group.membersCount : group.students.length);
    return TodayHeroCard(
      slot: slot,
      running: running,
      whenLabel: _whenLabel(s, slot, now),
      endTime: slotEndTime(slot.startTime, slot.durationMin),
      studentNames: names,
      studentsCount: count,
      busy: _openingLesson,
      onPressed: () => _openSlot(slot),
      onSubstitutionTap:
          slot.isSubstitution ? () => _openSubstitution(slot) : null,
    );
  }

  Widget _noLessonHero(AppStrings s) {
    return LiniyaCard(
      key: const Key('todayNoLessons'),
      radius: LiniyaRadii.cardLarge,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.heroNoMoreLessons,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: context.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            s.heroNoMoreLessonsHint,
            style: TextStyle(fontSize: 13, color: context.inkSubtle),
          ),
        ],
      ),
    );
  }

  Widget _tiles(AppStrings s, TodaySummary sum, DateTime now) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: LiniyaStatTile(
              key: const Key('kpiTodayLessons'),
              value: '${sum.today.length}',
              label: s.tileLessonsToday(sum.today.length),
              onTap: () => pushInTab<void>(
                context,
                (_) => ScheduleCalendarScreen(appState: widget.appState),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: LiniyaStatTile(
              key: const Key('kpiTodayStudents'),
              value: '${sum.studentsTotal}',
              label: s.tileStudents(sum.studentsTotal),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: LiniyaStatTile(
              key: const Key('kpiMonthSalary'),
              value:
                  Dirams.format(sum.monthDirams, currencyLabel: s.somoniShort),
              label: s.tileAccruedMonth(s.monthShort(now.month)),
              onTap: _openIncome,
            ),
          ),
        ],
      ),
    );
  }

  Widget _attention(AppStrings s, TodaySummary sum, int pendingInv) {
    final cards = <Widget>[
      for (final slot in sum.unmarked)
        TodayAttentionCard(
          key: Key('attentionUnmarked-${slot.groupId}-${slot.startTime}'),
          icon: Icons.schedule_rounded,
          title: s.attentionUnmarked(slot.startTime),
          subtitle: s.attentionUnmarkedSub(slot.groupName),
          actionLabel: s.attentionMarkAction,
          warning: true,
          onTap: () => _openSlot(slot),
        ),
      if (_pendingReviews > 0)
        TodayAttentionCard(
          key: const Key('todayReviewQueue'),
          icon: Icons.fact_check_outlined,
          title: s.attentionReviews(_pendingReviews),
          subtitle: s.attentionReviewsSub,
          onTap: () async {
            await pushInTab<void>(
              context,
              (_) => ReviewQueueScreen(appState: widget.appState),
            );
            if (mounted) _loadPendingReviewsCount();
          },
        ),
      if (pendingInv > 0)
        TodayAttentionCard(
          key: const Key('todayInvitationsTile'),
          icon: Icons.mark_email_unread_outlined,
          title: s.attentionInvitations(pendingInv),
          subtitle: s.attentionInvitationsSub,
          onTap: () => pushInTab<void>(
            context,
            (_) => StaffInvitationsScreen(appState: widget.appState),
          ),
        ),
    ];
    final total = cards.length;
    return Column(
      key: const Key('todayAttention'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: s.attentionTitle,
          trailing: Text(
            '$total',
            style: TextStyle(fontSize: 13, color: context.inkSubtle),
          ),
        ),
        PaginatedSection<Widget>(
          items: cards,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, card, __) => card,
        ),
      ],
    );
  }

  Widget _timeline(AppStrings s, TodaySummary sum, DateTime now) {
    return Column(
      key: const Key('todayTimeline'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: s.timelineTitle,
          subtitle: sum.today.isEmpty
              ? null
              : s.timelineProgress(sum.conducted, sum.today.length),
          trailing: TextButton(
            key: const Key('openCalendar'),
            onPressed: () => pushInTab<void>(
              context,
              (_) => ScheduleCalendarScreen(appState: widget.appState),
            ),
            child: Text(s.allSchedule),
          ),
        ),
        if (sum.today.isEmpty)
          EmptyState(title: s.timelineNoLessons, scene: EmptyScene.checklist)
        else
          PaginatedSection<LessonSlot>(
            items: sum.today,
            itemBuilder: (context, slot, index) => TodayTimelineRow(
              slot: slot,
              state: sum.stateOf(slot, now),
              subtitle: _timelineSubtitle(s, slot),
              isLast: index == sum.today.length - 1,
              onTap: () => _openSlot(slot),
            ),
          ),
      ],
    );
  }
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
