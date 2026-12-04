import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../catalog/catalog_map_screen.dart';
import '../shared/notifications_sheet.dart';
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
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final sess = widget.appState.session!;
    final unread = widget.appState.unreadNotificationsCount;

    final tabs = [
      _ParentChildrenTab(
        appState: widget.appState,
        onGoToPayments: () => setState(() => _index = 1),
      ),
      _ParentPaymentsTab(appState: widget.appState),
      CatalogMapScreen(appState: widget.appState, embedded: true),
      _ParentNotificationsTab(appState: widget.appState),
      ProfileScreen(appState: widget.appState),
    ];

    return AdaptiveScaffoldShell(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              sess.tenantName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              s.roleName('parent'),
              style: const TextStyle(
                fontSize: 12,
                color: LiniyaColors.slate200,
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
              widget.appState,
              childName: widget.appState.parentChildren.isNotEmpty
                  ? widget.appState.parentChildren.first.name
                  : 'Ученик',
            ),
          ),
          TextButton(
            onPressed: widget.appState.toggleLocale,
            child: Text(
              switch (widget.appState.locale) {
                AppLocale.ru => 'RU',
                AppLocale.tg => 'TJ',
                AppLocale.en => 'EN',
              },
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          NotificationsBellButton(
            appState: widget.appState,
            onOpen: () => showNotificationsSheet(context, widget.appState),
          ),
        ],
      ),
      body: widget.appState.isLoadingRoleData &&
              widget.appState.parentChildren.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(index: _index, children: tabs),
      selectedIndex: _index,
      onDestinationSelected: (i) => setState(() => _index = i),
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.family_restroom_outlined),
          selectedIcon: const Icon(Icons.family_restroom),
          label: s.tabChildren,
        ),
        NavigationDestination(
          icon: const Icon(Icons.payments_outlined),
          selectedIcon: const Icon(Icons.payments),
          label: s.tabPayments,
        ),
        NavigationDestination(
          icon: const Icon(Icons.map_outlined),
          selectedIcon: const Icon(Icons.map),
          label: s.tabCatalog,
        ),
        NavigationDestination(
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text('$unread'),
            child: const Icon(Icons.notifications_outlined),
          ),
          selectedIcon: const Icon(Icons.notifications),
          label: s.notificationsTitle,
        ),
        NavigationDestination(
          icon: const Icon(Icons.person_outline),
          selectedIcon: const Icon(Icons.person),
          label: s.tabProfile,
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
  String _attFilter = 'all'; // all | issues | graded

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

  Color _attBg(String status) {
    switch (status) {
      case 'present':
        return LiniyaColors.emerald50;
      case 'late':
        return LiniyaColors.amber50;
      case 'excused':
        return LiniyaColors.brandSubtle;
      default:
        return LiniyaColors.red50;
    }
  }

  Color _attFg(String status) {
    switch (status) {
      case 'present':
        return LiniyaColors.emerald800;
      case 'late':
        return LiniyaColors.amber700;
      case 'excused':
        return LiniyaColors.brandDark;
      default:
        return LiniyaColors.red700;
    }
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
                color: LiniyaColors.red50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: LiniyaColors.red200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: LiniyaColors.red700),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      err,
                      style: const TextStyle(
                        color: LiniyaColors.red700,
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
                            : LiniyaColors.brandSubtle,
                        child: Text(
                          c.name.isNotEmpty ? c.name[0] : '?',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: sel ? Colors.white : LiniyaColors.brandDark,
                          ),
                        ),
                      ),
                      label: Text(
                        c.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: sel
                              ? Colors.white
                              : (isDark
                                  ? LiniyaColors.darkText
                                  : LiniyaColors.heading),
                        ),
                      ),
                      selected: sel,
                      selectedColor: LiniyaColors.brand,
                      backgroundColor:
                          isDark ? LiniyaColors.darkSurface : Colors.white,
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
          HeroImageBanner(
            imageAsset: LiniyaAssets.heroCampus,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        child.name,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (child.isShadowProfile)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Без телефона',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${child.groupName} · ${child.branchName}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: LiniyaColors.slate200,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.confirmation_number_outlined,
                        value: '${child.lessonsLeft} ур.',
                        label: 'Остаток',
                        accent: child.lessonsLeft <= 2
                            ? LiniyaColors.amber200
                            : LiniyaColors.emerald100,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.event_available_outlined,
                        value: '${child.attendancePct}%',
                        label: 'Посещаемость',
                      ),
                    ),
                    const SizedBox(width: 8),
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
          if (child.lessonsLeft <= 2) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: LiniyaColors.amber50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: LiniyaColors.amber200),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: LiniyaColors.amber700,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Осталось ${child.lessonsLeft} оплаченных занятия. Пополните абонемент заранее.',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: LiniyaColors.amber700,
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
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: LiniyaColors.emerald50,
                child: Icon(
                  Icons.fact_check_outlined,
                  color: LiniyaColors.emerald700,
                ),
              ),
              title: Text(
                'Последнее занятие',
                style: TextStyle(
                  fontSize: 13,
                  color:
                      isDark ? LiniyaColors.darkSubtext : LiniyaColors.slate500,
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
          OutlinedButton.icon(
            onPressed: () => _openAbsenceNoticeDialog(child),
            icon: const Icon(Icons.event_busy_outlined, size: 18),
            label: Text(s.warnAbsence),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => showQrPassSheet(
                    context,
                    studentName: child.name,
                    qrToken: 'LINIYA-STU-${child.id}',
                    groupName: child.groupName,
                  ),
                  icon: const Icon(Icons.qr_code_2, size: 18),
                  label: Text(s.qrPassTitle),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => showCenterChatSheet(
                    context,
                    widget.appState,
                    childName: child.name,
                  ),
                  icon: const Icon(Icons.support_agent_outlined, size: 18),
                  label: Text(s.chatWithCenter),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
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
                      tooltip: '${a.subject} (${a.dateLabel}): ${_attStatusLabel(a)}',
                    ),
                  )
                  .toList(),
            ),
          ],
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
                      centerText: '${child.attendancePct}%',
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
                                s.tr3('Средний балл', 'Баҳои миёна', 'Avg grade'),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? LiniyaColors.darkSubtext
                                      : LiniyaColors.slate500,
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
                                  color: isDark
                                      ? LiniyaColors.darkSubtext
                                      : LiniyaColors.slate500,
                                ),
                              ),
                              Text(
                                childHw.isEmpty
                                    ? '—'
                                    : '$doneHwCnt/${childHw.length}',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: LiniyaColors.emerald700,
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
                          ? LiniyaColors.amber50
                          : LiniyaColors.brandSubtle,
                      child: Text(
                        ev.weekdayShort,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: ev.status == 'absent_notified'
                              ? LiniyaColors.amber700
                              : LiniyaColors.brandDark,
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
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: LiniyaColors.amber50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Уведомили',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: LiniyaColors.amber700,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ),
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
            ...filteredAttendance.map(
              (a) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: _attBg(a.status),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _attStatusLabel(a),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _attFg(a.status),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    a.subject,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${a.dateLabel} · ${a.timeLabel}${a.tag.isNotEmpty ? ' · ${a.tag}' : ''}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            if (a.grade != null)
                              Text(
                                '${a.grade}/${a.maxGrade}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: LiniyaColors.emerald700,
                                ),
                              ),
                          ],
                        ),
                        if (a.hasNegativeBehavior ||
                            a.hwStatus != 'none' ||
                            a.comment.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (a.hasNegativeBehavior)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: LiniyaColors.red50,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    s.tr3(
                                      'Замечание по поведению',
                                      'Огоҳӣ оид ба рафтор',
                                      'Behavior note',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: LiniyaColors.red700,
                                    ),
                                  ),
                                ),
                              if (a.hwStatus != 'none')
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: a.hwStatus == 'not_done'
                                        ? LiniyaColors.red50
                                        : (a.hwStatus == 'partial'
                                            ? LiniyaColors.amber50
                                            : LiniyaColors.emerald50),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _hwBadgeLabel(a.hwStatus, s),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: a.hwStatus == 'not_done'
                                          ? LiniyaColors.red700
                                          : (a.hwStatus == 'partial'
                                              ? LiniyaColors.amber700
                                              : LiniyaColors.emerald800),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (a.comment.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              a.comment,
                              style: TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                color: isDark
                                    ? LiniyaColors.darkSubtext
                                    : LiniyaColors.slate500,
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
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
            ...child.recentGrades.map(
              (g) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: LiniyaColors.brandSubtle,
                      child: Text(
                        '${g.grade}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: LiniyaColors.brandDark,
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
                              color: isDark
                                  ? LiniyaColors.darkSubtext
                                  : LiniyaColors.slate500,
                            ),
                          ),
                      ],
                    ),
                    trailing: Text(
                      'из ${g.maxGrade}',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? LiniyaColors.darkSubtext
                            : LiniyaColors.slate500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ..._buildChildHomeworksSection(child, s, cs, isDark),
          ..._buildMaterialsSection(s, cs),
          ..._buildClassStorySection(s, cs),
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
                const Icon(
                  Icons.emoji_events_outlined,
                  size: 18,
                  color: LiniyaColors.emerald700,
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
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: LiniyaColors.emerald700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                backgroundColor: LiniyaColors.red200,
                valueColor:
                    const AlwaysStoppedAnimation<Color>(LiniyaColors.emerald600),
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
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: LiniyaColors.emerald700,
                    ),
                  ),
                  Text(
                    '! $warnings ${s.tr3('замечания / опоздания', 'огоҳиҳо', 'alerts')}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: warnings > 0
                          ? LiniyaColors.red700
                          : (isDark
                              ? LiniyaColors.darkSubtext
                              : LiniyaColors.slate500),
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

  List<Widget> _buildChildHomeworksSection(
    ParentChildSummary child,
    AppStrings s,
    ColorScheme cs,
    bool isDark,
  ) {
    final childHw = widget.appState.homeworks
        .where((h) => h.studentId == child.id)
        .toList();
    final items =
        childHw.isNotEmpty ? childHw : widget.appState.homeworks.take(1).toList();
    if (items.isEmpty) return const [];
    return [
      const SizedBox(height: 16),
      Text(
        s.tr3('ДЗ на сдачу', 'Вазифаҳои хонагӣ', 'Homework to submit'),
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: cs.onSurface,
        ),
      ),
      const SizedBox(height: 8),
      ...items.map(
        (hw) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              title: Text(
                '${hw.subject} · ${hw.topic}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${hw.description} (${hw.dueLabel})'
                '${hw.grade != null ? ' · Оценка: ${hw.grade}/${hw.maxGrade}' : ''}',
                style: TextStyle(
                  fontSize: 12,
                  color:
                      isDark ? LiniyaColors.darkSubtext : LiniyaColors.slate500,
                ),
              ),
              trailing: TextButton(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await showSubmitHomeworkDialog(
                    context,
                    widget.appState,
                    hw,
                  );
                  if (ok == true && mounted) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(s.tr3(
                            'Ответ по ДЗ отправлен',
                            'Ҷавоби вазифа фиристода шуд',
                            'Homework submitted')),
                      ),
                    );
                  }
                },
                child: Text(
                  hw.status == 'assigned'
                      ? s.tr3('Сдать', 'Супоридан', 'Submit')
                      : s.tr3('Обновить', 'Навсозӣ', 'Update'),
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildMaterialsSection(AppStrings s, ColorScheme cs) {
    final mats = widget.appState.studentMaterials;
    if (mats.isEmpty) return const [];
    return [
      const SizedBox(height: 16),
      Text(
        s.tr3('Материалы курса', 'Маводҳои курс', 'Course materials'),
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: cs.onSurface,
        ),
      ),
      const SizedBox(height: 8),
      ...mats.take(4).map(
            (m) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  onTap: () => showMaterialPreviewSheet(context, m),
                  leading: CircleAvatar(
                    backgroundColor: LiniyaColors.brandSubtle,
                    child: Icon(
                      m.kind == 'video'
                          ? Icons.play_circle_outline
                          : (m.kind == 'text'
                              ? Icons.article_outlined
                              : Icons.menu_book_outlined),
                      color: LiniyaColors.brandDark,
                    ),
                  ),
                  title: Text(
                    m.title,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(m.urlOrSize, style: const TextStyle(fontSize: 12)),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            ),
          ),
    ];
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
      ...stories.map(
        (post) => Padding(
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selected = _attFilter == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected
              ? Colors.white
              : (isDark ? LiniyaColors.darkText : LiniyaColors.slate700),
        ),
      ),
      selected: selected,
      selectedColor: LiniyaColors.brand,
      backgroundColor: isDark ? LiniyaColors.darkSurface : Colors.white,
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
              style: const TextStyle(color: LiniyaColors.red700, fontSize: 12),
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
              style: const TextStyle(color: LiniyaColors.red700, fontSize: 12),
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

class _ParentPaymentsTab extends StatefulWidget {
  const _ParentPaymentsTab({required this.appState});

  final AppState appState;

  @override
  State<_ParentPaymentsTab> createState() => _ParentPaymentsTabState();
}

class _ParentPaymentsTabState extends State<_ParentPaymentsTab> {
  int _segment = 0; // 0 = invoices, 1 = receipts

  Future<void> _openPaymentConfirmSheet(ParentInvoice inv) async {
    final s = L10n.of(context);
    final matched = widget.appState.parentChildren
        .where((c) => c.id == inv.childId || c.name == inv.childName)
        .toList();
    final childCoins = matched.isNotEmpty ? matched.first.coins : 0;

    final paid = await showModalBottomSheet<ParentInvoice>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _PaymentConfirmSheet(
        appState: widget.appState,
        invoice: inv,
        availableCoins: childCoins,
      ),
    );
    if (paid != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Оплачено ${Dirams.format(paid.amountDirams, currencyLabel: s.somoniShort)} (${paid.childName}). Квитанция сформирована.',
          ),
        ),
      );
    }
  }

  void _openReceiptDetail(PaymentReceipt r) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ReceiptDetailSheet(receipt: r),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final invoices = widget.appState.parentInvoices;
    final receipts = widget.appState.parentReceipts;
    final dueInvoices = invoices.where((i) => !i.paid).toList();
    final totalDue = dueInvoices.fold<int>(0, (sum, i) => sum + i.amountDirams);

    return RefreshIndicator(
      onRefresh: widget.appState.refreshParentWorkspace,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          HeroImageBanner(
            imageAsset: LiniyaAssets.bgAbstract,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'К оплате по абонементам',
                  style: TextStyle(fontSize: 13, color: LiniyaColors.slate200),
                ),
                const SizedBox(height: 6),
                Text(
                  Dirams.format(totalDue, currencyLabel: s.somoniShort),
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.pending_actions_outlined,
                        value: '${dueInvoices.length}',
                        label: 'Ожидают оплаты',
                        accent: LiniyaColors.amber200,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.verified_outlined,
                        value: '${receipts.length}',
                        label: 'Квитанций',
                        accent: LiniyaColors.emerald100,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: [
              ButtonSegment(
                value: 0,
                icon: const Icon(Icons.receipt_outlined, size: 17),
                label: Text('${s.invoicesTab} (${invoices.length})'),
              ),
              ButtonSegment(
                value: 1,
                icon: const Icon(Icons.qr_code_2_outlined, size: 17),
                label: Text('${s.receiptsTab} (${receipts.length})'),
              ),
            ],
            selected: {_segment},
            onSelectionChanged: (sel) => setState(() => _segment = sel.first),
          ),
          const SizedBox(height: 14),
          if (_segment == 0) ...[
            if (invoices.isEmpty)
              const EmptyStateIllustration(
                title: 'Счетов нет',
                subtitle: 'Все абонементы оплачены, новых счетов пока нет.',
              )
            else
              ...invoices.map((inv) {
                final overdue = !inv.paid && inv.overdue;
                final badgeBg = inv.paid
                    ? LiniyaColors.emerald50
                    : (overdue ? LiniyaColors.red50 : LiniyaColors.amber50);
                final badgeFg = inv.paid
                    ? LiniyaColors.emerald800
                    : (overdue ? LiniyaColors.red700 : LiniyaColors.amber700);
                final badgeLabel = inv.paid
                    ? 'Оплачен'
                    : (overdue ? 'Просрочен' : 'Ожидает');

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    shape: overdue
                        ? RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(color: LiniyaColors.red600),
                          )
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  inv.title,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  badgeLabel,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: badgeFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${inv.childName} · Срок: ${inv.dueDate}',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? LiniyaColors.darkSubtext
                                  : LiniyaColors.slate500,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                Dirams.format(
                                  inv.amountDirams,
                                  currencyLabel: s.somoniShort,
                                ),
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: cs.onSurface,
                                ),
                              ),
                              if (!inv.paid)
                                ElevatedButton(
                                  onPressed: () =>
                                      _openPaymentConfirmSheet(inv),
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size(0, 40),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    backgroundColor: LiniyaColors.emerald600,
                                  ),
                                  child: Text(s.payNow),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ] else ...[
            if (receipts.isEmpty)
              const EmptyStateIllustration(
                title: 'Квитанций пока нет',
                subtitle:
                    'После оплаты абонемента здесь появится электронная квитанция.',
              )
            else
              ...receipts.map(
                (r) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      onTap: () => _openReceiptDetail(r),
                      leading: const CircleAvatar(
                        backgroundColor: LiniyaColors.emerald50,
                        child: Icon(
                          Icons.qr_code_2_outlined,
                          color: LiniyaColors.emerald700,
                        ),
                      ),
                      title: Text(
                        '${r.receiptNumber} · ${r.childName}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        '${r.title}\n${r.methodLabel} · ${s.formatDateTime(r.paidAt)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            Dirams.format(
                              r.paidAmountDirams,
                              currencyLabel: s.somoniShort,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: LiniyaColors.emerald700,
                            ),
                          ),
                          Text(
                            'Открыть ›',
                            style: TextStyle(fontSize: 11, color: cs.primary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _PaymentConfirmSheet extends StatefulWidget {
  const _PaymentConfirmSheet({
    required this.appState,
    required this.invoice,
    required this.availableCoins,
  });

  final AppState appState;
  final ParentInvoice invoice;
  final int availableCoins;

  @override
  State<_PaymentConfirmSheet> createState() => _PaymentConfirmSheetState();
}

class _PaymentConfirmSheetState extends State<_PaymentConfirmSheet> {
  ParentPaymentMethod _method = ParentPaymentMethod.acquiringCard;
  bool _usePoints = false;
  int _pointsToUse = 0;
  bool _submitting = false;
  String? _err;

  int get _maxPoints {
    // 1 балл = 50 дирам; максимум 50% счёта -> amountDirams ~/ 100
    final halfCap = widget.invoice.amountDirams ~/ 100;
    return math.min(widget.availableCoins, halfCap);
  }

  String _methodLabel(ParentPaymentMethod m) {
    switch (m) {
      case ParentPaymentMethod.acquiringCard:
        return 'Карта / Эквайринг';
      case ParentPaymentMethod.bankTransfer:
        return 'Банковский перевод';
      case ParentPaymentMethod.centerCash:
        return 'Наличные в кассе центра';
    }
  }

  Future<void> _confirmPay() async {
    final s = L10n.of(context);
    setState(() {
      _submitting = true;
      _err = null;
    });
    try {
      final paid = await widget.appState.payParentInvoice(
        widget.invoice.id,
        method: _method,
        pointsToUse: _usePoints ? _pointsToUse : 0,
      );
      if (mounted) Navigator.pop(context, paid);
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _err = formatUserError(e, s);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final maxPts = _maxPoints;
    final activePts = _usePoints ? _pointsToUse : 0;
    final discountDirams = activePts * 50;
    final payableDirams = widget.invoice.amountDirams - discountDirams;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Подтверждение оплаты',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.invoice.title} · ${widget.invoice.childName}',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? LiniyaColors.darkSubtext : LiniyaColors.slate500,
              ),
            ),
            if (_err != null) ...[
              const SizedBox(height: 8),
              Text(
                _err!,
                style: const TextStyle(color: LiniyaColors.red700, fontSize: 13),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              'Способ оплаты',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ParentPaymentMethod.values.map((m) {
                final sel = _method == m;
                return ChoiceChip(
                  label: Text(_methodLabel(m)),
                  selected: sel,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _method = m),
                );
              }).toList(),
            ),
            if (maxPts > 0) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Списать бонусные баллы (доступно ${widget.availableCoins} б.)',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: const Text(
                  '1 балл = 0,50 с. · до 50% от суммы счёта',
                  style: TextStyle(fontSize: 11),
                ),
                value: _usePoints,
                onChanged: (v) => setState(() {
                  _usePoints = v;
                  if (v && _pointsToUse == 0) {
                    _pointsToUse = maxPts;
                  }
                }),
              ),
              if (_usePoints && maxPts > 1)
                Slider(
                  min: 1,
                  max: maxPts.toDouble(),
                  divisions: maxPts - 1,
                  label: '$_pointsToUse б.',
                  value: _pointsToUse.clamp(1, maxPts).toDouble(),
                  onChanged: (v) => setState(() => _pointsToUse = v.round()),
                ),
            ],
            const Divider(height: 20),
            Row(
              children: [
                const Expanded(child: Text('Сумма счёта:')),
                const SizedBox(width: 8),
                Text(
                  Dirams.format(
                    widget.invoice.amountDirams,
                    currencyLabel: s.somoniShort,
                  ),
                ),
              ],
            ),
            if (discountDirams > 0) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(child: Text('Скидка баллами ($activePts б.):')),
                  const SizedBox(width: 8),
                  Text(
                    '-${Dirams.format(discountDirams, currencyLabel: s.somoniShort)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: LiniyaColors.emerald700,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Итого к оплате:',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  Dirams.format(payableDirams, currencyLabel: s.somoniShort),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: LiniyaColors.emerald700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ElevatedButton(
            onPressed: _submitting ? null : _confirmPay,
            style: ElevatedButton.styleFrom(
              backgroundColor: LiniyaColors.emerald600,
            ),
            child: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                    : const Text('Подтвердить оплату'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptDetailSheet extends StatelessWidget {
  const _ReceiptDetailSheet({required this.receipt});

  final PaymentReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      receipt.receiptNumber,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                    ),
                    Text(
                      receipt.centerName,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? LiniyaColors.darkSubtext
                            : LiniyaColors.slate500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: LiniyaColors.slate200),
                ),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: CustomPaint(
                    painter: _QrMatrixPainter(seed: receipt.id + receipt.paidAmountDirams),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: LiniyaColors.amber50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: LiniyaColors.amber200),
            ),
            child: const Text(
              'Внутренняя электронная квитанция (не является фискальным чеком)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: LiniyaColors.amber700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _row(context, 'Ученик', receipt.childName),
          const Divider(height: 14),
          _row(context, 'Назначение', receipt.title),
          const Divider(height: 14),
          _row(context, 'Способ оплаты', receipt.methodLabel),
          const Divider(height: 14),
          _row(context, 'Дата', s.formatDateTime(receipt.paidAt)),
          const Divider(height: 14),
          if (receipt.pointsDiscountDirams > 0) ...[
            _row(
              context,
              'Скидка баллами',
              '-${Dirams.format(receipt.pointsDiscountDirams, currencyLabel: s.somoniShort)}',
            ),
            const Divider(height: 14),
          ],
          _row(
            context,
            'Итого оплачено',
            Dirams.format(receipt.paidAmountDirams, currencyLabel: s.somoniShort),
            bold: true,
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: () {
              final messenger = ScaffoldMessenger.of(context);
              final text = 'Квитанция ${receipt.receiptNumber}\n'
                  'Центр: ${receipt.centerName}\n'
                  'Ученик: ${receipt.childName}\n'
                  'Назначение: ${receipt.title}\n'
                  'Способ оплаты: ${receipt.methodLabel}\n'
                  'Дата: ${s.formatDateTime(receipt.paidAt)}\n'
                  'Оплачено: ${Dirams.format(receipt.paidAmountDirams, currencyLabel: s.somoniShort)}';
              Clipboard.setData(ClipboardData(text: text)).then<void>(
                (_) {},
                onError: (_, __) {},
              );
              Navigator.pop(context);
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    s.tr3(
                      'Квитанция скопирована в буфер обмена',
                      'Расид нусхабардорӣ шуд',
                      'Receipt copied to clipboard',
                    ),
                  ),
                ),
              );
            },
            icon: const Icon(Icons.copy_outlined, size: 18),
            label: Text(
              s.tr3('Скопировать квитанцию', 'Нусхабардории расид', 'Copy receipt'),
            ),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.close),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value,
      {bool bold = false}) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? LiniyaColors.darkSubtext : LiniyaColors.slate500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: bold ? 16 : 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: bold ? LiniyaColors.emerald700 : cs.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  const _QrMatrixPainter({required this.seed});

  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF0F1B2D);
    const grid = 9;
    final cell = size.width / grid;
    for (var r = 0; r < grid; r++) {
      for (var c = 0; c < grid; c++) {
        final corner = (r < 3 && c < 3) ||
            (r < 3 && c >= grid - 3) ||
            (r >= grid - 3 && c < 3);
        final filled =
            corner || (((r * 31 + c * 17 + seed) % 3) == 0);
        if (filled) {
          canvas.drawRect(
            Rect.fromLTWH(c * cell, r * cell, cell - 0.6, cell - 0.6),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrMatrixPainter oldDelegate) =>
      oldDelegate.seed != seed;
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
            ...items.map((n) {
              final unreadCardColor = isDark
                  ? LiniyaColors.emerald800.withValues(alpha: 0.35)
                  : LiniyaColors.emerald50;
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
                          ? (isDark
                              ? LiniyaColors.darkCanvas
                              : LiniyaColors.slate100)
                          : LiniyaColors.emerald600,
                      child: Icon(
                        _iconForKind(n.kind),
                        color: n.read
                            ? (isDark
                                ? LiniyaColors.darkSubtext
                                : LiniyaColors.slate700)
                            : Colors.white,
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
            }),
        ],
      ),
    );
  }
}
