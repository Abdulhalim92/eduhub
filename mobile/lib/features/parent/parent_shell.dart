
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/components.dart';
import '../../app/design/paginated_list.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import '../catalog/catalog_map_screen.dart';

import '../shared/notifications_sheet.dart';
import 'parent_child_badges.dart';
import 'parent_payments_tab.dart';
import 'parent_ratings_section.dart';
import '../shared/profile_screen.dart';

/// Контур Родителя (LRN-PRN-010, LRN-PRN-020, LRN-PRN-040, CTR-FIN-030, SYS-DOC-010):
/// контроль посещаемости и успеваемости детей, shadow-профили, уведомление о пропуске,
/// оплата в дирамах с бонусными баллами, электронные квитанции и каталог центров.
class ParentShell extends StatefulWidget {
  const ParentShell({super.key, required this.appState});

  final AppState appState;

  @override
  State<ParentShell> createState() => _ParentShellState();
}

class _ParentShellState extends State<ParentShell> {
  AppState get _app => widget.appState;
  final TabbedShellController _tabs = TabbedShellController();

  WidgetBuilder _root(Widget Function() screen) =>
      (_) => AnimatedBuilder(animation: _app, builder: (_, __) => screen());

  PreferredSizeWidget _appBar(BuildContext context) {
    final s = L10n.of(context);
    final sess = _app.session!;
    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            sess.tenantName,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          Text(
            s.roleName('parent'),
            style: TextStyle(
              fontSize: 12,
              color: context.onHeaderMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: s.chatWithCenter,
          icon: const Icon(Icons.support_agent_outlined),
          onPressed: () => showCenterChatSheet(
            context,
            _app,
            childName: _app.parentChildren.isNotEmpty
                ? _app.parentChildren.first.name
                : 'Ученик',
            children: [for (final c in _app.parentChildren) c.name],
          ),
        ),
        TextButton(
          onPressed: _app.toggleLocale,
          child: Text(
            switch (_app.locale) {
              AppLocale.ru => 'RU',
              AppLocale.tg => 'TJ',
              AppLocale.en => 'EN',
            },
            style: TextStyle(
              color: context.onHeader,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        NotificationsBellButton(
          appState: _app,
          onOpen: () => showNotificationsSheet(context, _app),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final unread = _app.unreadNotificationsCount;
    final loading = _app.isLoadingRoleData && _app.parentChildren.isEmpty;

    return TabbedShell(
      key: ValueKey('parent-${_app.session!.tenantId}'),
      controller: _tabs,
      rootAppBarBuilder: (context, _) => _appBar(context),
      overlay: loading
          ? const Center(child: CircularProgressIndicator())
          : null,
      tabs: [
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.family_restroom_outlined),
            selectedIcon: const Icon(Icons.family_restroom),
            label: s.tabChildren,
          ),
          rootBuilder: _root(() => _ParentChildrenTab(
                appState: _app,
                onGoToPayments: () => _tabs.goTo(1),
              )),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.payments_outlined),
            selectedIcon: const Icon(Icons.payments),
            label: s.tabPayments,
          ),
          rootBuilder: _root(() => ParentPaymentsTab(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.map_outlined),
            selectedIcon: const Icon(Icons.map),
            label: s.tabCatalog,
          ),
          rootBuilder:
              _root(() => CatalogMapScreen(appState: _app, embedded: true)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_outlined),
            ),
            selectedIcon: const Icon(Icons.notifications),
            label: s.notificationsTitle,
          ),
          rootBuilder: _root(() => _ParentNotificationsTab(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: s.tabProfile,
          ),
          rootBuilder: _root(() => ProfileScreen(appState: _app)),
        ),
      ],
    );
  }
}

class _ParentChildrenTab extends StatefulWidget {
  const _ParentChildrenTab({
    required this.appState,
    required this.onGoToPayments,
  });

  final AppState appState;
  final VoidCallback onGoToPayments;

  @override
  State<_ParentChildrenTab> createState() => _ParentChildrenTabState();
}

class _ParentChildrenTabState extends State<_ParentChildrenTab> {
  int _selectedIdx = 0;
  int _section = 0; // 0 = overview, 1 = progress, 2 = class & center
  String _attFilter = 'all'; // all | issues | graded

  @override
  void initState() {
    super.initState();
    widget.appState.payments.addListener(_onPaymentsChanged);
    if (!widget.appState.payments.loaded) widget.appState.payments.refresh();
  }

  @override
  void dispose() {
    widget.appState.payments.removeListener(_onPaymentsChanged);
    super.dispose();
  }

  void _onPaymentsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openAddShadowChildDialog() async {
    final s = L10n.of(context);
    final created = await showDialog<ParentChildSummary>(
      context: context,
      builder: (_) => _AddShadowChildDialog(appState: widget.appState),
    );
    if (created != null && mounted) {
      final list = widget.appState.parentChildren;
      final idx = list.indexWhere((c) => c.id == created.id);
      setState(() {
        if (idx >= 0) _selectedIdx = idx;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${s.addShadowChild}: ${created.name} добавлен'),
        ),
      );
    }
  }

  Future<void> _openAbsenceNoticeDialog(ParentChildSummary child) async {
    final schedule = widget.appState.scheduleForChild(child.id);
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => _AbsenceNoticeDialog(
        appState: widget.appState,
        child: child,
        schedule: schedule,
      ),
    );
    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Уведомление о пропуске для ${child.name} отправлено преподавателю',
          ),
        ),
      );
    }
  }

  String _attStatusLabel(AttendanceRecordItem item) {
    switch (item.status) {
      case 'present':
        return 'Был';
      case 'late':
        return item.lateMin > 0 ? 'Опоздал (${item.lateMin}м)' : 'Опоздал';
      case 'excused':
        return 'Уважит.';
      default:
        return 'Не был';
    }
  }

  Color _attFg(BuildContext context, String status) {
    switch (status) {
      case 'present':
        return context.successFg;
      case 'late':
        return context.warningFg;
      case 'excused':
        return context.infoFg;
      default:
        return context.dangerFg;
    }
  }

  /// Компактная строка ленты посещаемости: точка-статус, предмет, «дата · время ·
  /// статус», мелкие бейджи поведения/ДЗ, комментарий; оценка справа.
  Widget _attendanceRow(
      BuildContext context, AppStrings s, AttendanceRecordItem a) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 9,
            height: 9,
            margin: const EdgeInsets.only(top: 5),
            decoration: BoxDecoration(
              color: _attFg(context, a.status),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        a.subject,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (a.grade != null)
                      Text(
                        '${a.grade}/${a.maxGrade}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: context.successFg,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${a.dateLabel} · ${a.timeLabel} · ${_attStatusLabel(a)}'
                  '${a.tag.isNotEmpty ? ' · ${a.tag}' : ''}',
                  style: TextStyle(fontSize: 12, color: context.inkSubtle),
                ),
                if (a.hasNegativeBehavior || a.hwStatus != 'none') ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 10,
                    runSpacing: 2,
                    children: [
                      if (a.hasNegativeBehavior)
                        Text(
                          '• ${s.tr3('Замечание', 'Огоҳӣ', 'Behavior note')}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: context.dangerFg,
                          ),
                        ),
                      if (a.hwStatus != 'none')
                        Text(
                          '• ${_hwBadgeLabel(a.hwStatus, s)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: a.hwStatus == 'not_done'
                                ? context.dangerFg
                                : (a.hwStatus == 'partial'
                                    ? context.warningFg
                                    : context.successFg),
                          ),
                        ),
                    ],
                  ),
                ],
                if (a.comment.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    a.comment,
                    style: TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: context.inkSubtle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final children = widget.appState.parentChildren;
    final err = widget.appState.roleDataError;

    if (children.isEmpty) {
      return RefreshIndicator(
        onRefresh: widget.appState.refreshParentWorkspace,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EmptyStateIllustration(
              title: err != null
                  ? 'Ошибка загрузки данных'
                  : 'Дети не привязаны',
              subtitle: err ??
                  'Добавьте ребёнка (shadow-профиль без телефона) или обратитесь к администратору центра.',
              actionLabel: s.addShadowChild,
              onAction: _openAddShadowChildDialog,
            ),
          ],
        ),
      );
    }

    final safeIdx = _selectedIdx.clamp(0, children.length - 1);
    final child = children[safeIdx];
    final childDue = widget.appState.payments.charges
        .where((c) => c.childId == child.id)
        .fold<int>(0, (sum, c) => sum + c.remainingDirams);
    final childSchedule = widget.appState.scheduleForChild(child.id);
    final allAttendance = widget.appState.attendanceForChild(child.id);
    final filteredAttendance = allAttendance.where((a) {
      if (_attFilter == 'issues') {
        return a.status == 'late' || a.status == 'absent';
      }
      if (_attFilter == 'graded') {
        return a.grade != null;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: widget.appState.refreshParentWorkspace,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          if (err != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.dangerBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark
                      ? LiniyaColors.darkRedFg.withValues(alpha: 0.35)
                      : LiniyaColors.red200,
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: context.dangerFg),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      err,
                      style: TextStyle(
                        color: context.dangerFg,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.appState.refreshParentWorkspace,
                    child: Text(s.retry),
                  ),
                ],
              ),
            ),
          ],
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ...List.generate(children.length, (i) {
                  final c = children[i];
                  final sel = i == safeIdx;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: CircleAvatar(
                        backgroundColor: sel
                            ? Colors.white.withValues(alpha: 0.25)
                            : context.infoBg,
                        child: Text(
                          c.name.isNotEmpty ? c.name[0] : '?',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: sel ? cs.onPrimary : context.infoFg,
                          ),
                        ),
                      ),
                      label: Text(
                        c.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: sel ? cs.onPrimary : context.ink,
                        ),
                      ),
                      selected: sel,
                      selectedColor: cs.primary,
                      backgroundColor: cs.surface,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _selectedIdx = i),
                    ),
                  );
                }),
                ActionChip(
                  avatar: const Icon(Icons.person_add_alt_1_outlined, size: 16),
                  label: const Text('Добавить ребёнка'),
                  onPressed: _openAddShadowChildDialog,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SummaryPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SubjectBadge(subject: child.groupName, size: 46),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            child.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: context.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${child.groupName} · ${child.branchName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: context.inkSubtle,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (child.isShadowProfile) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: context.altSurface,
                          borderRadius:
                              BorderRadius.circular(LiniyaRadii.pill),
                          border: Border.all(color: context.hairline),
                        ),
                        child: Text(
                          'Без телефона',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: context.inkSubtle,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.account_balance_wallet_outlined,
                        value: Dirams.format(childDue,
                            currencyLabel: s.somoniShort),
                        label: s.toPay,
                      ),
                    ),
                    const SizedBox.shrink(),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.event_available_outlined,
                        value: pctLabel(child.attendancePct),
                        label: 'Посещаемость',
                      ),
                    ),
                    const SizedBox.shrink(),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.stars_outlined,
                        value: '${child.coins} б.',
                        label: 'Баллы',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ...widget.appState.pendingNps.map(
            (p) => Padding(
              padding: const EdgeInsets.only(top: 12),
              child: NpsRatingCard(appState: widget.appState, pending: p),
            ),
          ),
          if (childDue > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.warningBg,
                borderRadius: BorderRadius.circular(LiniyaRadii.card),
                border: Border.all(
                  color: context.warningFg.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: context.warningFg,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.monthlyDebt(Dirams.format(childDue,
                          currencyLabel: s.somoniShort)),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: context.warningFg,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onGoToPayments,
                    child: const Text('Оплатить'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              visualDensity: VisualDensity.compact,
            ),
            segments: [
              ButtonSegment(
                value: 0,
                label: Text(
                  s.tr3('Обзор', 'Назар', 'Overview'),
                  key: const Key('parent-segment-overview'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              ButtonSegment(
                value: 1,
                label: Text(
                  s.tr3('Успехи', 'Дастовардҳо', 'Progress'),
                  key: const Key('parent-segment-progress'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              ButtonSegment(
                value: 2,
                label: Text(
                  s.tr3('Класс и центр', 'Синф ва марказ', 'Class & center'),
                  key: const Key('parent-segment-center'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
            selected: {_section},
            onSelectionChanged: (sel) => setState(() => _section = sel.first),
          ),
          const SizedBox(height: 12),
          if (_section == 0) ...[
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: context.successBg,
                  child: Icon(
                    Icons.fact_check_outlined,
                    color: context.successFg,
                  ),
                ),
                title: Text(
                  'Последнее занятие',
                  style: TextStyle(
                    fontSize: 13,
                    color: context.inkSubtle,
                  ),
                ),
                subtitle: Text(
                  child.lastStatus,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _openAbsenceNoticeDialog(child),
                    icon: const Icon(Icons.event_busy_outlined, size: 18),
                    label: Text(
                      s.warnAbsence,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => showQrPassSheet(
                      context,
                      studentName: child.name,
                      qrToken: 'LINIYA-STU-${child.id}',
                      groupName: child.groupName,
                    ),
                    icon: const Icon(Icons.qr_code_2, size: 18),
                    label: Text(
                      s.qrPassTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Builder(builder: (_) {
              final gradedList = child.recentGrades;
              final avgStr = gradedList.isEmpty
                  ? '—'
                  : (gradedList.fold<int>(0, (sum, g) => sum + g.grade) /
                          gradedList.length)
                      .toStringAsFixed(1);
              final childHw = widget.appState.homeworks
                  .where((h) => h.studentId == child.id)
                  .toList();
              final doneHwCnt = childHw
                  .where((h) => h.status == 'submitted' || h.status == 'graded')
                  .length;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      AnimatedProgressRing(
                        progress: (child.attendancePct / 100).clamp(0.0, 1.0),
                        centerText: pctLabel(child.attendancePct),
                        caption: s.tr3('Явка', 'Ҳозир.', 'Attend.'),
                        size: 60,
                        strokeWidth: 6,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.tr3('Средний балл', 'Баҳои миёна',
                                      'Avg grade'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: context.inkSubtle,
                                  ),
                                ),
                                Text(
                                  avgStr,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.tr3('Сдача ДЗ', 'Вазифаҳо', 'HW done'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: context.inkSubtle,
                                  ),
                                ),
                                Text(
                                  childHw.isEmpty
                                      ? '—'
                                      : '$doneHwCnt/${childHw.length}',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: context.successFg,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 16),
            Text(
              'Ближайшее расписание',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            if (childSchedule.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('Ближайших занятий пока нет.'),
                ),
              )
            else
              ...childSchedule.map(
                (ev) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: ev.status == 'absent_notified'
                            ? context.warningBg
                            : context.infoBg,
                        child: Text(
                          ev.weekdayShort,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: ev.status == 'absent_notified'
                                ? context.warningFg
                                : context.infoFg,
                          ),
                        ),
                      ),
                      title: Text(
                        '${ev.dateLabel} · ${ev.timeRange} · ${ev.subject}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        '${ev.teacherName} · ${ev.room}${ev.topic.isNotEmpty ? ' · ${ev.topic}' : ''}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: ev.status == 'absent_notified'
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: context.warningBg,
                                borderRadius:
                                    BorderRadius.circular(LiniyaRadii.pill),
                              ),
                              child: Text(
                                'Уведомили',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: context.warningFg,
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
              ),
          ] else if (_section == 1) ...[
            _buildBehaviorBalanceCard(allAttendance, s, cs, isDark),
            if (allAttendance.isNotEmpty) ...[
              const SizedBox(height: 12),
              ActivityPulseStrip(
                title: s.tr3(
                  'Пульс посещаемости',
                  'Набзи ҳозиршавӣ',
                  'Attendance Pulse',
                ),
                items: allAttendance
                    .take(8)
                    .toList()
                    .reversed
                    .map(
                      (a) => ActivityPulseItem(
                        label: a.dateLabel.length > 6
                            ? a.dateLabel.substring(0, 6)
                            : a.dateLabel,
                        status: a.status,
                        tooltip:
                            '${a.subject} (${a.dateLabel}): ${_attStatusLabel(a)}',
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Лента посещаемости',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _attChip('Все', 'all'),
                  const SizedBox(width: 8),
                  _attChip('Опоздания и пропуски', 'issues'),
                  const SizedBox(width: 8),
                  _attChip('С оценкой', 'graded'),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (filteredAttendance.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('Событий по выбранному фильтру нет.'),
                ),
              )
            else
              Card(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: PaginatedSection(
                    items: filteredAttendance,
                    resetKey: _attFilter,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, a, _) =>
                        _attendanceRow(context, s, a),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              'Успеваемость и оценки',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            if (child.recentGrades.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('Оценок пока нет.'),
                ),
              )
            else
              PaginatedSection(
                items: child.recentGrades,
                resetKey: child.id,
                itemBuilder: (context, g, _) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: context.infoBg,
                        child: Text(
                          '${g.grade}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: context.infoFg,
                          ),
                        ),
                      ),
                      title: Text(
                        g.topic,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${g.subject} · ${g.dateLabel}${g.tag.isNotEmpty ? ' · ${g.tag}' : ''}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          if (g.comment.isNotEmpty)
                            Text(
                              g.comment,
                              style: TextStyle(
                                fontSize: 11,
                                fontStyle: FontStyle.italic,
                                color: context.inkSubtle,
                              ),
                            ),
                        ],
                      ),
                      trailing: Text(
                        'из ${g.maxGrade}',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.inkSubtle,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ParentChildBadges(appState: widget.appState, childId: child.id),
          ] else ...[
            Card(
              child: ListTile(
                onTap: () => showCenterChatSheet(
                  context,
                  widget.appState,
                  childName: child.name,
                  children: [
                    for (final c in widget.appState.parentChildren) c.name,
                  ],
                ),
                leading: CircleAvatar(
                  backgroundColor: context.infoBg,
                  child: Icon(
                    Icons.support_agent_outlined,
                    color: context.infoFg,
                  ),
                ),
                title: Text(
                  s.chatWithCenter,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  'Написать администратору или преподавателю',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.inkSubtle,
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
              ),
            ),
            ParentRatingsSection(appState: widget.appState, child: child),
            // Материалы и сдачи заданий родителю не показываем (req: родитель #6).
            ..._buildClassStorySection(s, cs),
          ],
        ],
      ),
    );
  }

  Widget _buildBehaviorBalanceCard(
    List<AttendanceRecordItem> records,
    AppStrings s,
    ColorScheme cs,
    bool isDark,
  ) {
    var positive = 0;
    var warnings = 0;
    for (final r in records) {
      if (r.hasNegativeBehavior || r.status == 'absent' || r.status == 'late') {
        warnings++;
      }
      if (r.status == 'present' && !r.hasNegativeBehavior) {
        positive++;
      }
    }
    final total = positive + warnings;
    final ratio = total == 0 ? 1.0 : positive / total;
    final pct = (ratio * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.emoji_events_outlined,
                  size: 18,
                  color: context.successFg,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.tr3('Баланс поведения (ClassDojo)',
                        'Тавозуни рафтор (ClassDojo)', 'Behavior balance'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                Text(
                  '$pct%',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: context.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(LiniyaRadii.pill),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: context.dangerBg,
                valueColor: AlwaysStoppedAnimation<Color>(context.accent),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    '+ $positive ${s.tr3('позитив', 'мусбат', 'positive')}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.successFg,
                    ),
                  ),
                  Text(
                    '! $warnings ${s.tr3('замечания / опоздания', 'огоҳиҳо', 'alerts')}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: warnings > 0
                          ? context.dangerFg
                          : context.inkSubtle,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _hwBadgeLabel(String status, AppStrings s) {
    switch (status) {
      case 'done':
        return s.tr3('ДЗ: Сдано', 'Вазифа: Супорид', 'HW: Done');
      case 'partial':
        return s.tr3('ДЗ: Частично', 'Вазифа: Қисман', 'HW: Partial');
      case 'not_done':
        return s.tr3('ДЗ: Не сделано', 'Вазифа: Накард', 'HW: Missing');
      default:
        return '';
    }
  }

  List<Widget> _buildClassStorySection(AppStrings s, ColorScheme cs) {
    final stories = widget.appState.classStories;
    if (stories.isEmpty) return const [];
    return [
      const SizedBox(height: 16),
      Text(
        s.classStoryTitle,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: cs.onSurface,
        ),
      ),
      const SizedBox(height: 8),
      PaginatedSection(
        items: stories,
        itemBuilder: (context, post, _) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ClassStoryCard(
            post: post,
            onToggleLike: () => widget.appState.toggleStoryReaction(post.id),
          ),
        ),
      ),
    ];
  }

  Widget _attChip(String label, String value) {
    final cs = Theme.of(context).colorScheme;
    final selected = _attFilter == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? cs.onPrimary : context.ink,
        ),
      ),
      selected: selected,
      selectedColor: cs.primary,
      backgroundColor: cs.surface,
      showCheckmark: false,
      onSelected: (_) => setState(() => _attFilter = value),
    );
  }
}

class _AddShadowChildDialog extends StatefulWidget {
  const _AddShadowChildDialog({required this.appState});

  final AppState appState;

  @override
  State<_AddShadowChildDialog> createState() => _AddShadowChildDialogState();
}

class _AddShadowChildDialogState extends State<_AddShadowChildDialog> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController(text: '9');
  bool _saving = false;
  String? _err;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return AlertDialog(
      title: Text(s.addShadowChild),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_err != null) ...[
            Text(
              _err!,
              style: TextStyle(color: context.dangerFg, fontSize: 12),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Имя и фамилия ребёнка',
              hintText: 'Самир Рахимов',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _ageCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Возраст (лет)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        ElevatedButton(
          onPressed: _saving
              ? null
              : () async {
                  final age = int.tryParse(_ageCtrl.text.trim()) ?? 0;
                  setState(() {
                    _saving = true;
                    _err = null;
                  });
                  try {
                    final child = await widget.appState.addShadowChild(
                      name: _nameCtrl.text,
                      age: age,
                    );
                    if (context.mounted) Navigator.pop(context, child);
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _saving = false;
                        _err = formatUserError(e, s);
                      });
                    }
                  }
                },
          child: Text(s.save),
        ),
      ],
    );
  }
}

class _AbsenceNoticeDialog extends StatefulWidget {
  const _AbsenceNoticeDialog({
    required this.appState,
    required this.child,
    required this.schedule,
  });

  final AppState appState;
  final ParentChildSummary child;
  final List<ScheduleEventItem> schedule;

  @override
  State<_AbsenceNoticeDialog> createState() => _AbsenceNoticeDialogState();
}

class _AbsenceNoticeDialogState extends State<_AbsenceNoticeDialog> {
  late String _selectedDateLabel;
  final _reasonCtrl = TextEditingController();
  bool _saving = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _selectedDateLabel = widget.schedule.isNotEmpty
        ? widget.schedule.first.dateLabel
        : 'Сегодня';
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final options = <String>{
      if (widget.schedule.isNotEmpty)
        ...widget.schedule.map((e) => e.dateLabel),
      'Сегодня',
      'Завтра',
    }.toList();

    return AlertDialog(
      title: Text('${s.warnAbsence}: ${widget.child.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_err != null) ...[
            Text(
              _err!,
              style: TextStyle(color: context.dangerFg, fontSize: 12),
            ),
            const SizedBox(height: 8),
          ],
          DropdownButtonFormField<String>(
            initialValue: _selectedDateLabel,
            decoration: const InputDecoration(labelText: 'День занятия'),
            items: options
                .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _selectedDateLabel = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _reasonCtrl,
            decoration: const InputDecoration(
              labelText: 'Причина пропуска',
              hintText: 'Посещение врача / семейные обстоятельства',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(s.cancel),
        ),
        ElevatedButton(
          onPressed: _saving
              ? null
              : () async {
                  setState(() {
                    _saving = true;
                    _err = null;
                  });
                  try {
                    await widget.appState.submitAbsenceNotice(
                      childId: widget.child.id,
                      dateLabel: _selectedDateLabel,
                      reason: _reasonCtrl.text,
                    );
                    if (context.mounted) Navigator.pop(context, true);
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _saving = false;
                        _err = formatUserError(e, s);
                      });
                    }
                  }
                },
          child: Text(s.save),
        ),
      ],
    );
  }
}

class _ParentNotificationsTab extends StatelessWidget {
  const _ParentNotificationsTab({required this.appState});

  final AppState appState;

  IconData _iconForKind(String kind) {
    switch (kind) {
      case 'payment':
        return Icons.payments_outlined;
      case 'nps':
        return Icons.star_outline_rounded;
      case 'lead':
        return Icons.event_available_outlined;
      default:
        return Icons.notifications_active_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = appState.notifications;

    return RefreshIndicator(
      onRefresh: appState.refreshParentWorkspace,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.notificationsTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
              if (appState.unreadNotificationsCount > 0)
                TextButton(
                  onPressed: appState.markAllNotificationsRead,
                  child: Text(s.markAllRead),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            const EmptyStateIllustration(
              title: 'Уведомлений нет',
              subtitle:
                  'Здесь будут появляться отметки посещаемости, оценки и напоминания об оплате.',
            )
          else
            PaginatedSection(
              items: items,
              itemBuilder: (context, n, _) {
              final unreadCardColor = context.successBg.withValues(
                alpha: isDark ? 0.38 : 0.72,
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  color: n.read ? null : unreadCardColor,
                  child: ListTile(
                    onTap: n.read
                        ? null
                        : () => appState.markNotificationRead(n.id),
                    leading: CircleAvatar(
                      backgroundColor: n.read
                          ? context.altSurface
                          : context.accent,
                      child: Icon(
                        _iconForKind(n.kind),
                        color: n.read ? context.inkSubtle : cs.onPrimary,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      n.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      n.body,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
              );
            },
            ),
        ],
      ),
    );
  }
}
