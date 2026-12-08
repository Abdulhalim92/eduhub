import 'package:flutter/material.dart';

import '../../app/design/paginated_list.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import 'admin_sections.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import '../shared/notifications_sheet.dart';
import '../shared/profile_screen.dart';
import 'payments_reconcile_screen.dart';

/// Лёгкий мобильный контур Администратора и Владельца центра (CTR-DSH-010, NFR-CLI-010):
/// оперативный пульс посещаемости, тревожные сигналы, QR чек-ин, чат с родителями и заявки.
class CenterAdminShell extends StatefulWidget {
  const CenterAdminShell({super.key, required this.appState});

  final AppState appState;

  @override
  State<CenterAdminShell> createState() => _CenterAdminShellState();
}

class _CenterAdminShellState extends State<CenterAdminShell> {
  AppState get _app => widget.appState;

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
            s.roleName(sess.role),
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
          key: const Key('adminPaymentsEntry'),
          tooltip: s.adminEntryTitle,
          icon: const Icon(Icons.fact_check_outlined),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => PaymentsReconcileScreen(appState: _app))),
        ),
        IconButton(
          tooltip: s.retry,
          icon: const Icon(Icons.refresh),
          onPressed: _app.refreshAdminWorkspace,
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
    final openIncidents =
        _app.centerIncidents.where((i) => !i.resolved).length;
    final loading = _app.isLoadingRoleData && _app.centerDashboard == null;

    return TabbedShell(
      key: ValueKey('admin-${_app.session!.tenantId}'),
      rootAppBarBuilder: (context, _) => _appBar(context),
      overlay: loading
          ? const Center(child: CircularProgressIndicator())
          : null,
      tabs: [
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard),
            label: s.tabDashboard,
          ),
          rootBuilder: _root(() => _AdminDashboardTab(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: Badge(
              isLabelVisible: openIncidents > 0,
              label: Text('$openIncidents'),
              child: const Icon(Icons.warning_amber_outlined),
            ),
            selectedIcon: const Icon(Icons.warning_amber),
            label: s.tabAlerts,
          ),
          rootBuilder: _root(() => _AdminAlertsTab(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.forum_outlined),
            selectedIcon: const Icon(Icons.forum),
            label: s.tabChats,
          ),
          rootBuilder: _root(() => _AdminChatsTab(appState: _app)),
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

class _AdminDashboardTab extends StatefulWidget {
  const _AdminDashboardTab({required this.appState});

  final AppState appState;

  @override
  State<_AdminDashboardTab> createState() => _AdminDashboardTabState();
}

class _AdminDashboardTabState extends State<_AdminDashboardTab> {
  int _section = 0; // 0 = Сегодня, 1 = Управление

  AppState get appState => widget.appState;

  Future<void> _openQrCheckInDialog(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await showDialog<String>(
      context: context,
      builder: (_) => const _QrCheckInDialog(),
    );
    if (res == null || res.isEmpty) return;
    try {
      final msg = await appState.checkInStudentByQr(res);
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(formatUserError(e, appState.strings))),
      );
    }
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  Widget _sectionsCard(BuildContext context, AppStrings s) {
    final cs = Theme.of(context).colorScheme;
    Widget tile(IconData icon, String title, VoidCallback onTap, {Key? key}) =>
        ListTile(
          key: key,
          leading: Icon(icon, color: cs.primary),
          title: Text(title),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        );
    return Card(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                s.tr3('Разделы центра', 'Бахшҳои марказ', 'Center sections'),
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant),
              ),
            ),
          ),
          tile(
            Icons.groups_2_outlined,
            s.tr3('Ученики и посещаемость', 'Донишҷӯён ва ҳозирӣ',
                'Students & attendance'),
            () => _push(context, AdminStudentsScreen(appState: appState)),
            key: const Key('adminNavStudents'),
          ),
          const Divider(height: 1),
          tile(
            Icons.event_note_outlined,
            s.tr3('Группы и расписание', 'Гурӯҳҳо ва ҷадвал', 'Groups & schedule'),
            () => _push(context, AdminGroupsScreen(appState: appState)),
            key: const Key('adminNavGroups'),
          ),
          const Divider(height: 1),
          tile(
            Icons.request_quote_outlined,
            s.tr3('Начисления и долги', 'Ҳисобҳо ва қарзҳо', 'Charges & debts'),
            () => _push(context, AdminChargesScreen(appState: appState)),
            key: const Key('adminNavCharges'),
          ),
          const Divider(height: 1),
          tile(
            Icons.point_of_sale_outlined,
            s.tr3('Касса и сверка', 'Касса ва санҷиш', 'Cash & reconcile'),
            () => _push(context, PaymentsReconcileScreen(appState: appState)),
            key: const Key('adminNavCash'),
          ),
          const Divider(height: 1),
          tile(
            Icons.badge_outlined,
            s.tr3('Штат', 'Кормандон', 'Staff'),
            () => _push(context, AdminStaffScreen(appState: appState)),
            key: const Key('adminNavStaff'),
          ),
          const Divider(height: 1),
          tile(
            Icons.reviews_outlined,
            s.tr3('Оценки центра (NPS)', 'Баҳои марказ', 'Center NPS'),
            () => _push(context, AdminNpsScreen(appState: appState)),
            key: const Key('adminNavNps'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final dash = appState.centerDashboard;
    final err = appState.roleDataError;

    if (dash == null) {
      return RefreshIndicator(
        onRefresh: appState.refreshAdminWorkspace,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EmptyStateIllustration(
              title: err ?? s.tr3('Нет данных дашборда', 'Маълумот нест', 'No dashboard data'),
              subtitle: s.tr3(
                'Потяните вниз для обновления сводки центра.',
                'Барои навсозӣ ба поён кашед.',
                'Pull to refresh center summary.',
              ),
              actionLabel: s.retry,
              onAction: appState.refreshAdminWorkspace,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: appState.refreshAdminWorkspace,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          SummaryPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.tr3('Пульс учебного центра', 'Набзи маркази таълимӣ', 'Center Pulse'),
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: context.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${dash.activeGroups} групп · ${dash.lessonsToday} уроков сегодня · риск оттока: ${dash.churnRiskCount}',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.inkSubtle,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.groups_outlined,
                        value: '${dash.totalStudents}',
                        label: s.tr3('Учеников', 'Донишҷӯён', 'Students'),
                      ),
                    ),
                    const SizedBox.shrink(),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.event_available_outlined,
                        value: '${dash.attendancePct}%',
                        label: s.tr3('Явка', 'Ҳозиршавӣ', 'Attendance'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.schedule_outlined,
                        value: '${dash.absentToday}/${dash.lateToday}',
                        label: s.tr3('Проп. / Опозд.', 'Ғоиб / Дер', 'Absent / Late'),
                      ),
                    ),
                    const SizedBox.shrink(),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.warning_amber_rounded,
                        value: '${dash.openIncidentsCount}',
                        label: s.tr3('Открытых сигналов', 'Огоҳиҳои фаъол', 'Open alerts'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              visualDensity: VisualDensity.compact,
            ),
            segments: [
              ButtonSegment(
                value: 0,
                label: Text(
                  s.tr3('Сегодня', 'Имрӯз', 'Today'),
                  key: const Key('admin-segment-today'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              ButtonSegment(
                value: 1,
                label: Text(
                  s.tr3('Управление', 'Идоракунӣ', 'Manage'),
                  key: const Key('admin-segment-manage'),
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
                  child: Icon(Icons.qr_code_scanner, color: context.successFg),
                ),
                title: Text(
                  s.tr3('Быстрый QR чек-ин на входе',
                      'QR-қайди зуд дар даромадгоҳ', 'Quick QR check-in'),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  s.tr3(
                    'Отметить приход ученика по пропуску LINIYA-STU-...',
                    'Қайди вуруд бо рамзи QR',
                    'Check in student via QR token',
                  ),
                  style: TextStyle(fontSize: 12, color: context.inkSubtle),
                ),
                trailing: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => _openQrCheckInDialog(context),
                  child: Text(s.tr3('QR чек-ин', 'QR қайд', 'QR Check-in')),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    AnimatedProgressRing(
                      progress: (dash.attendancePct / 100).clamp(0.0, 1.0),
                      centerText: '${dash.attendancePct}%',
                      caption: s.tr3('Явка', 'Ҳозир.', 'Attend.'),
                      size: 58,
                      strokeWidth: 5.5,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr3(
                              'Сводка дисциплины сегодня',
                              'Хулосаи интизом имрӯз',
                              'Today discipline summary',
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            s.tr3(
                              'Пропуски: ${dash.absentToday} · Опоздания: ${dash.lateToday} · Риск оттока: ${dash.churnRiskCount}',
                              'Ғоиб: ${dash.absentToday} · Дер: ${dash.lateToday} · Хатари рафтан: ${dash.churnRiskCount}',
                              'Absent: ${dash.absentToday} · Late: ${dash.lateToday} · Churn risk: ${dash.churnRiskCount}',
                            ),
                            style: TextStyle(
                              fontSize: 12,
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
            const SizedBox(height: 16),
            Text(
              s.tr3('Ближайшие занятия', 'Дарсҳои наздик', 'Nearest lessons'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            if (dash.nearestLessons.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('Ближайших занятий сегодня нет.'),
                ),
              )
            else
              ...dash.nearestLessons.map(
                (g) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: context.infoBg,
                        child: Icon(Icons.school_outlined, color: context.infoFg),
                      ),
                      title: Text(
                        g.groupName,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${g.courseName} · ${g.branchName}\n${g.teacherName} · ${g.nextLessonLabel}',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.inkSubtle,
                        ),
                      ),
                      isThreeLine: true,
                      trailing: Chip(
                        label: Text('${g.membersCount}/${g.capacity}'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ),
              ),
          ] else ...[
            _sectionsCard(context, s),
            const SizedBox(height: 16),
            Text(
              s.tr3(
                'Группы с низкой заполняемостью (<50%)',
                'Гурӯҳҳои кампӯр (<50%)',
                'Low-occupancy groups (<50%)',
              ),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            if (dash.lowOccupancyGroups.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    s.tr3('Все группы заполнены оптимально.',
                        'Ҳамаи гурӯҳҳо пуранд.',
                        'All groups have healthy occupancy.'),
                  ),
                ),
              )
            else
              PaginatedSection(
                items: dash.lowOccupancyGroups,
                itemBuilder: (context, g, _) {
                  final ratio = g.capacity > 0
                      ? (g.membersCount / g.capacity).clamp(0.0, 1.0)
                      : 0.0;
                  final pct = (ratio * 100).round();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor: context.warningBg,
                                  child: Text(
                                    '$pct%',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: context.warningFg,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        g.groupName,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        '${g.branchName} · ${g.teacherName} · ${g.membersCount} из ${g.capacity} мест',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: context.inkSubtle,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 5,
                                backgroundColor: context.hairline,
                                color: context.warningFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _AdminAlertsTab extends StatefulWidget {
  const _AdminAlertsTab({required this.appState});

  final AppState appState;

  @override
  State<_AdminAlertsTab> createState() => _AdminAlertsTabState();
}

class _AdminAlertsTabState extends State<_AdminAlertsTab> {
  String _filter = 'open'; // open | all

  IconData _kindIcon(String kind) {
    switch (kind) {
      case 'absent':
        return Icons.person_off_outlined;
      case 'late':
        return Icons.access_time_outlined;
      case 'behavior':
        return Icons.report_problem_outlined;
      case 'homework':
        return Icons.assignment_late_outlined;
      case 'nps':
        return Icons.star_half_outlined;
      default:
        return Icons.warning_amber_outlined;
    }
  }

  Future<void> _openResolveDialog(CenterIncident inc) async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _ResolveIncidentDialog(incident: inc),
    );
    if (note == null) return;
    await widget.appState.resolveIncident(inc.id, note: note);
    if (mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(s.tr3('Сигнал закрыт', 'Огоҳӣ пӯшида шуд', 'Alert resolved')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final all = widget.appState.centerIncidents;
    final items = _filter == 'open'
        ? all.where((i) => !i.resolved).toList()
        : all;

    return RefreshIndicator(
      onRefresh: widget.appState.refreshAdminWorkspace,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              ChoiceChip(
                label: Text(s.tr3('Открытые', 'Фаъол', 'Open')),
                selected: _filter == 'open',
                showCheckmark: false,
                onSelected: (_) => setState(() => _filter = 'open'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(s.all),
                selected: _filter == 'all',
                showCheckmark: false,
                onSelected: (_) => setState(() => _filter = 'all'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            EmptyStateIllustration(
              title: s.tr3('Открытых сигналов нет', 'Огоҳиҳои фаъол нест', 'No open alerts'),
              subtitle: s.tr3(
                'Все пропуски, опоздания и инциденты отработаны.',
                'Ҳамаи огоҳиҳо баррасӣ шуданд.',
                'All attendance and behavior alerts are resolved.',
              ),
            )
          else
            PaginatedSection(
              items: items,
              itemBuilder: (context, inc, _) {
                final high = inc.severity == 'high';
                final badgeBg = inc.resolved
                    ? context.successBg
                    : (high ? context.dangerBg : context.warningBg);
                final badgeFg = inc.resolved
                    ? context.successFg
                    : (high ? context.dangerFg : context.warningFg);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor:
                                    high ? context.dangerBg : context.warningBg,
                                child: Icon(
                                  _kindIcon(inc.kind),
                                  size: 18,
                                  color: high
                                      ? context.dangerFg
                                      : context.warningFg,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      inc.title,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${inc.studentName} · ${inc.groupName} · ${inc.branchName}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: context.inkSubtle,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  inc.resolved
                                      ? s.tr3('Решён', 'Ҳал шуд', 'Resolved')
                                      : (high
                                          ? s.tr3('Срочно', 'Муҳим', 'High')
                                          : s.tr3('Контроль', 'Назорат', 'Medium')),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: badgeFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(inc.details, style: const TextStyle(fontSize: 13)),
                          const SizedBox(height: 4),
                          Text(
                            'Педагог: ${inc.teacherName}',
                            style: TextStyle(
                              fontSize: 11,
                              color: context.inkSubtle,
                            ),
                          ),
                          if (inc.resolutionNote.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Итог: ${inc.resolutionNote}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: context.successFg,
                              ),
                            ),
                          ],
                          if (!inc.resolved) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: () => showCenterChatSheet(
                                    context,
                                    widget.appState,
                                    childName: inc.studentName,
                                  ),
                                  icon: const Icon(Icons.forum_outlined, size: 16),
                                  label: Text(s.tr3('Чат с родителем', 'Чат бо волид', 'Parent chat')),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _openResolveDialog(inc),
                                  icon: const Icon(Icons.check_circle_outline, size: 16),
                                  label: Text(
                                    s.tr3('Разобрать / Закрыть', 'Баррасӣ / Пӯшидан',
                                        'Resolve / Close'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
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

class _AdminChatsTab extends StatefulWidget {
  const _AdminChatsTab({required this.appState});

  final AppState appState;

  @override
  State<_AdminChatsTab> createState() => _AdminChatsTabState();
}

class _AdminChatsTabState extends State<_AdminChatsTab> {
  final _msgCtrl = TextEditingController();
  bool _sending = false;
  int _section = 0; // 0 = Чаты, 1 = Заявки CRM

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      _msgCtrl.clear();
      await widget.appState.sendCenterChatMessage(
        text: text,
        childName: 'Алишер Рахимов',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(formatUserError(e, widget.appState.strings))),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final chats = widget.appState.centerChats;
    final leads = widget.appState.trialLeads;
    final leadsLabel = leads.isEmpty
        ? s.tr3('Заявки CRM', 'Дархостҳо', 'CRM leads')
        : '${s.tr3('Заявки CRM', 'Дархостҳо', 'CRM leads')} (${leads.length})';

    return RefreshIndicator(
      onRefresh: widget.appState.refreshAdminWorkspace,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<int>(
            segments: [
              ButtonSegment<int>(
                value: 0,
                icon: const Icon(Icons.forum_outlined, size: 18),
                label: Text(
                  s.tr3('Чаты', 'Чатҳо', 'Chats'),
                  key: const Key('admin-chats-segment-chat'),
                ),
              ),
              ButtonSegment<int>(
                value: 1,
                icon: const Icon(Icons.person_search_outlined, size: 18),
                label: Text(
                  leadsLabel,
                  key: const Key('admin-chats-segment-leads'),
                ),
              ),
            ],
            selected: {_section},
            onSelectionChanged: (sel) => setState(() => _section = sel.first),
          ),
          const SizedBox(height: 14),
          if (_section == 0) ...[
            Text(
              s.tr3('Чат с родителями', 'Чат бо волидон', 'Parent chats'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              s.tr3(
                'Преподаватели защищены от прямых ЛС — коммуникацию ведёт администратор.',
                'Омӯзгорон аз паёмҳои шахсӣ муҳофизат шудаанд.',
                'Teachers are protected from DMs — center admin handles parent messages.',
              ),
              style: TextStyle(
                fontSize: 12,
                color: context.inkSubtle,
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (chats.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text('Сообщений пока нет.'),
                      )
                    else
                      ...chats.map((m) {
                        final isAdmin = m.senderRole == 'admin';
                        return Align(
                          alignment: isAdmin
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            constraints: const BoxConstraints(maxWidth: 300),
                            decoration: BoxDecoration(
                              color: isAdmin ? cs.primary : context.altSurface,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${m.parentName} · ${m.childName}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: isAdmin
                                        ? cs.onPrimary.withValues(alpha: 0.78)
                                        : context.inkSubtle,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  m.text,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isAdmin ? cs.onPrimary : cs.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _msgCtrl,
                            onSubmitted: (_) => _send(),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: s.tr3(
                                'Ответить родителю...',
                                'Ба волидайн ҷавоб диҳед...',
                                'Reply to parent...',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          onPressed: _sending ? null : _send,
                          icon: const Icon(Icons.send_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            Text(
              s.tr3('Заявки на пробный урок', 'Дархостҳо ба дарси санҷишӣ', 'Trial lesson leads'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            if (leads.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('Новых заявок пока нет.'),
                ),
              )
            else
              PaginatedSection(
                items: leads,
                itemBuilder: (context, l, _) {
                  final enrolled = l.status == 'enrolled';
                  final activeLead =
                      l.status == 'scheduled' || l.status == 'visited';
                  final statusBg = enrolled
                      ? context.successBg
                      : (activeLead ? context.infoBg : context.warningBg);
                  final statusFg = enrolled
                      ? context.successFg
                      : (activeLead ? context.infoFg : context.warningFg);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: context.successBg,
                          child: Icon(Icons.person_search_outlined,
                              color: context.successFg),
                        ),
                        title: Text(
                          '${l.childName} (${l.childAge} лет) · ${l.direction}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          '${l.branchName} · ${l.preferredTime}\n${l.phone}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          initialValue: l.status,
                          tooltip: s.tr3('Изменить статус заявки', 'Тағйири мақом', 'Change status'),
                          onSelected: (nextStatus) async {
                            final messenger = ScaffoldMessenger.of(context);
                            try {
                              await widget.appState.updateTrialLeadStatus(
                                leadId: l.id,
                                status: nextStatus,
                              );
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    s.tr3(
                                      'Статус заявки обновлён',
                                      'Мақоми дархост нав шуд',
                                      'Lead status updated',
                                    ),
                                  ),
                                ),
                              );
                            } catch (e) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(formatUserError(e, s)),
                                ),
                              );
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'new',
                              child: Text(s.tr3('Новая', 'Нав', 'New')),
                            ),
                            PopupMenuItem(
                              value: 'scheduled',
                              child: Text(s.tr3('Пробный назначен', 'Таъин шуд', 'Scheduled')),
                            ),
                            PopupMenuItem(
                              value: 'visited',
                              child: Text(s.tr3('Посетил урок', 'Омад', 'Visited')),
                            ),
                            PopupMenuItem(
                              value: 'enrolled',
                              child: Text(s.tr3('Записан в группу', 'Қабул шуд', 'Enrolled')),
                            ),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  switch (l.status) {
                                    'scheduled' => s.tr3('Назначен', 'Таъин', 'Scheduled'),
                                    'visited' => s.tr3('Посетил', 'Омад', 'Visited'),
                                    'enrolled' => s.tr3('Записан', 'Қабул', 'Enrolled'),
                                    _ => s.tr3('Новая', 'Нав', 'New'),
                                  },
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: statusFg,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(Icons.arrow_drop_down, size: 16),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _QrCheckInDialog extends StatefulWidget {
  const _QrCheckInDialog();

  @override
  State<_QrCheckInDialog> createState() => _QrCheckInDialogState();
}

class _QrCheckInDialogState extends State<_QrCheckInDialog> {
  final _ctrl = TextEditingController(text: 'LINIYA-STU-101');

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return AlertDialog(
      title: Text(
        s.tr3('QR чек-ин ученика', 'QR-қайди донишҷӯ', 'Student QR check-in'),
      ),
      content: TextField(
        controller: _ctrl,
        decoration: InputDecoration(
          labelText: s.tr3(
            'Код пропуска (напр. LINIYA-STU-101)',
            'Рамзи QR (мас. LINIYA-STU-101)',
            'QR token (e.g. LINIYA-STU-101)',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: Text(s.tr3('Отметить вход', 'Қайди вуруд', 'Check in')),
        ),
      ],
    );
  }
}

class _ResolveIncidentDialog extends StatefulWidget {
  const _ResolveIncidentDialog({required this.incident});

  final CenterIncident incident;

  @override
  State<_ResolveIncidentDialog> createState() => _ResolveIncidentDialogState();
}

class _ResolveIncidentDialogState extends State<_ResolveIncidentDialog> {
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return AlertDialog(
      title: Text(s.tr3('Разобрать сигнал', 'Баррасии огоҳӣ', 'Resolve alert')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.incident.studentName} · ${widget.incident.title}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: s.tr3(
                'Комментарий администратора',
                'Шарҳи маъмур',
                'Resolution note',
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _noteCtrl.text.trim()),
          child: Text(s.tr3('Закрыть сигнал', 'Пӯшидани огоҳӣ', 'Close alert')),
        ),
      ],
    );
  }
}
