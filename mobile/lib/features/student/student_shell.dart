import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/design.dart';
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
import '../shared/profile_screen.dart';
import 'student_charges_screen.dart';
import '../teacher/tests_screen.dart';

/// Контур Ученика (LRN-PRN-030, BR-036): прогресс, расписание и ДЗ,
/// тесты с фиксацией попытки, материалы, магазин наград, оценка уроков (NPS) и профиль.
class StudentShell extends StatefulWidget {
  const StudentShell({super.key, required this.appState});

  final AppState appState;

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell> {
  AppState get _app => widget.appState;

  /// Корень вкладки пересобирается при изменении AppState (вложенный Navigator
  /// сам по себе не перестраивает корневой маршрут).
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
            s.roleName('student'),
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
          tooltip: s.qrPassTitle,
          onPressed: () {
            final dash = _app.studentDashboard;
            final sid = _app.session?.studentId ?? 101;
            showQrPassSheet(
              context,
              studentName: dash?.studentName ?? 'Алишер Рахимов',
              groupName: dash?.groupName ?? '',
              qrToken: 'LINIYA-STU-$sid',
            );
          },
          icon: const Icon(Icons.qr_code_2),
        ),
        IconButton(
          tooltip: s.catalogTitle,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CatalogMapScreen(appState: _app),
            ),
          ),
          icon: const Icon(Icons.map_outlined),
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
    final loading = _app.isLoadingRoleData && _app.studentDashboard == null;
    return TabbedShell(
      // Другой центр/роль = другая оболочка: внутренняя история не переносится.
      key: ValueKey('student-${_app.session!.tenantId}'),
      rootAppBarBuilder: (context, _) => _appBar(context),
      overlay: loading
          ? const Center(child: CircularProgressIndicator())
          : null,
      tabs: [
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: s.tabHome,
          ),
          rootBuilder: _root(() => _StudentHomeTab(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.school_outlined),
            selectedIcon: const Icon(Icons.school),
            label: s.tr3('Учёба', 'Таҳсил', 'Study'),
          ),
          rootBuilder: _root(() => _StudentStudyTab(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.quiz_outlined),
            selectedIcon: const Icon(Icons.quiz),
            label: s.tabTests,
          ),
          rootBuilder: _root(() => _StudentTestsTab(appState: _app)),
        ),
        TabbedShellTab(
          destination: NavigationDestination(
            icon: const Icon(Icons.card_giftcard_outlined),
            selectedIcon: const Icon(Icons.card_giftcard),
            label: s.tabRewards,
          ),
          rootBuilder: _root(() => _StudentRewardsTab(appState: _app)),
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

class _StudentHomeTab extends StatelessWidget {
  const _StudentHomeTab({required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final dash = appState.studentDashboard;
    final err = appState.roleDataError;

    if (dash == null) {
      return RefreshIndicator(
        onRefresh: appState.refreshStudentWorkspace,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EmptyStateIllustration(
              title: err != null
                  ? 'Ошибка загрузки данных'
                  : 'Данные ученика не загружены',
              subtitle:
                  err ?? 'Потяните вниз, чтобы обновить расписание и оценки.',
              actionLabel: s.retry,
              onAction: appState.refreshStudentWorkspace,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: appState.refreshStudentWorkspace,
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
                  color: context.dangerFg.withValues(alpha: 0.35),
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
                    onPressed: appState.refreshStudentWorkspace,
                    child: Text(s.retry),
                  ),
                ],
              ),
            ),
          ],
          SummaryPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SubjectBadge(
                      subject: dash.courseName.isNotEmpty
                          ? dash.courseName
                          : dash.groupName,
                      size: 46,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dash.studentName,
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
                            '${dash.groupName} · ${dash.courseName}',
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
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.stars_rounded,
                        value: '${dash.coins} б.',
                        label: 'Мои монеты',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: StatKpiTile(
                        icon: Icons.check_circle_outline,
                        value: pctLabel(dash.attendancePct),
                        label: 'Посещаемость',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          ...appState.pendingNps.map(
            (p) => Padding(
              padding: const EdgeInsets.only(top: 12),
              child: NpsRatingCard(appState: appState, pending: p),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  SubjectBadge(subject: dash.courseName, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ближайшее занятие',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.accent,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dash.nextLessonTime,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dash.branchName,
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
          if (dash.age >= 14) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: dash.monthlyDebtDirams > 0
                      ? context.warningBg
                      : context.successBg,
                  child: Icon(
                    dash.monthlyDebtDirams > 0
                        ? Icons.account_balance_wallet_outlined
                        : Icons.verified_outlined,
                    color: dash.monthlyDebtDirams > 0
                        ? context.warningFg
                        : context.successFg,
                  ),
                ),
                title: Text(
                  dash.monthlyDebtDirams > 0
                      ? s.monthlyDebt(Dirams.format(dash.monthlyDebtDirams,
                          currencyLabel: s.somoniShort))
                      : s.noDebt,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => StudentChargesScreen(appState: appState))),
                trailing: const Icon(Icons.chevron_right),
                subtitle: Text(
                  s.studentIsPaidByParent,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.inkSubtle,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Последние оценки и отзывы',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          PaginatedSection<StudentGradeItem>(
            items: dash.recentGrades,
            itemBuilder: (context, g, _) => _gradeCard(context, g),
          ),
        ],
      ),
    );
  }

  String _kindLabel(String kind) {
    switch (kind) {
      case 'homework':
        return 'ДЗ';
      case 'exam':
        return 'Контр.';
      default:
        return 'Урок';
    }
  }

  Widget _gradeCard(BuildContext context, StudentGradeItem g) {
    final pct = g.maxGrade > 0 ? g.grade / g.maxGrade : 0.0;
    final good = pct >= 0.8;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: good ? context.successBg : context.warningBg,
            child: Text(
              '${g.grade}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: good ? context.successFg : context.warningFg,
              ),
            ),
          ),
          title: Text(
            '${g.topic} · ${_kindLabel(g.gradeKind)}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${g.subject} · ${g.dateLabel}${g.tag.isNotEmpty ? ' · ${g.tag}' : ''}',
                style: const TextStyle(fontSize: 12),
              ),
              if (g.comment.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    g.comment,
                    style: TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: context.inkSubtle,
                    ),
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
    );
  }
}

class _StudentStudyTab extends StatefulWidget {
  const _StudentStudyTab({required this.appState});

  final AppState appState;

  @override
  State<_StudentStudyTab> createState() => _StudentStudyTabState();
}

class _StudentStudyTabState extends State<_StudentStudyTab> {
  int _segment = 0; // 0 = schedule, 1 = homework, 2 = materials
  String _kind = 'all';
  String _hwFilter = 'all'; // all | assigned | submitted | graded

  IconData _iconForKind(String kind) {
    switch (kind) {
      case 'video':
        return Icons.play_circle_outline;
      case 'slides':
        return Icons.slideshow_outlined;
      case 'plan':
        return Icons.fact_check_outlined;
      case 'text':
        return Icons.article_outlined;
      default:
        return Icons.picture_as_pdf_outlined;
    }
  }

  void _openClassStorySheet(BuildContext context, AppStrings s) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (_, scrollCtrl) => AnimatedBuilder(
            animation: widget.appState,
            builder: (sheetCtx, __) {
              final stories = widget.appState.classStories;
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.classStoryTitle,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: sheetCtx.ink,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: s.close,
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: stories.isEmpty
                          ? const Center(
                              child: EmptyStateIllustration(
                                title: 'Лента группы пока пуста',
                                subtitle:
                                    'Фото и новости с уроков появятся здесь.',
                              ),
                            )
                          : ListView.builder(
                              controller: scrollCtrl,
                              itemCount: stories.length,
                              itemBuilder: (_, index) {
                                final post = stories[index];
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: ClassStoryCard(
                                    post: post,
                                    onToggleLike: () => widget.appState
                                        .toggleStoryReaction(post.id),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  (String label, Color bg, Color fg) _hwStatusStyle(
      String status, AppStrings s) {
    switch (status) {
      case 'submitted':
        return (
          s.tr3('На проверке', 'Дар санҷиш', 'Submitted'),
          context.infoBg,
          context.infoFg,
        );
      case 'graded':
        return (
          s.tr3('Проверено', 'Санҷида шуд', 'Graded'),
          context.successBg,
          context.successFg,
        );
      case 'needs_revision':
        return (
          s.tr3('На доработку', 'Бозсозӣ', 'Needs revision'),
          context.warningBg,
          context.warningFg,
        );
      default:
        return (
          s.tr3('Назначено', 'Таъин шуд', 'Assigned'),
          context.altSurface,
          context.inkSubtle,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final schedule = widget.appState.studentSchedule;
    final homeworks = widget.appState.homeworks;
    final doneHw = widget.appState.doneHomeworkIds;
    final mats = widget.appState.studentMaterials;
    final readIds = widget.appState.readMaterialIds;
    final stories = widget.appState.classStories;
    final filteredMats =
        _kind == 'all' ? mats : mats.where((m) => m.kind == _kind).toList();

    return RefreshIndicator(
      onRefresh: widget.appState.refreshStudentWorkspace,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          SummaryPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.tr('Учебный процесс', 'Раванди таълим'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: context.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${schedule.length} занятий · ${homeworks.length} ДЗ · ${mats.length} материалов',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.inkSubtle,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              visualDensity: VisualDensity.compact,
            ),
            segments: [
              ButtonSegment(
                value: 0,
                label: Text(
                  s.tr('Уроки', 'Дарсҳо'),
                  key: const Key('study-segment-schedule'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              ButtonSegment(
                value: 1,
                label: Text(
                  s.tr('ДЗ', 'Вазифа'),
                  key: const Key('study-segment-hw'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              ButtonSegment(
                value: 2,
                label: Text(
                  s.tabMaterials,
                  key: const Key('study-segment-materials'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
            selected: {_segment},
            onSelectionChanged: (sel) => setState(() => _segment = sel.first),
          ),
          const SizedBox(height: 12),
          if (_segment == 0) ...[
            if (schedule.isEmpty)
              const EmptyStateIllustration(
                title: 'Расписание пока пусто',
                subtitle: 'Занятия вашей группы появятся здесь.',
              )
            else
              ...schedule.map((ev) {
                final isDone = doneHw.contains(ev.id);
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
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: ev.isToday
                                      ? context.successBg
                                      : context.infoBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${ev.weekdayShort} · ${ev.dateLabel}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: ev.isToday
                                        ? context.successFg
                                        : context.infoFg,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${ev.timeRange} · ${ev.room}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: context.inkSubtle,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            ev.subject,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${ev.groupName} · ${ev.teacherName}',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.inkSubtle,
                            ),
                          ),
                          if (ev.topic.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Тема: ${ev.topic}',
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurface,
                              ),
                            ),
                          ],
                          if (ev.homework.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: isDone
                                    ? context.successBg
                                    : context.altSurface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isDone
                                      ? context.accent
                                      : context.hairline,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Checkbox(
                                    value: isDone,
                                    activeColor: context.accent,
                                    visualDensity: VisualDensity.compact,
                                    onChanged: (_) => widget.appState
                                        .toggleHomeworkDone(ev.id),
                                  ),
                                  Expanded(
                                    child: Text(
                                      'ДЗ: ${ev.homework}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        decoration: isDone
                                            ? TextDecoration.lineThrough
                                            : null,
                                        color: isDone
                                            ? context.successFg
                                            : cs.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }),
            if (stories.isNotEmpty) ...[
              const SizedBox(height: 4),
              Card(
                child: ListTile(
                  key: const Key('study-class-story-btn'),
                  onTap: () => _openClassStorySheet(context, s),
                  leading: CircleAvatar(
                    backgroundColor: context.infoBg,
                    child: Icon(
                      Icons.photo_library_outlined,
                      color: context.infoFg,
                    ),
                  ),
                  title: Text(
                    s.classStoryTitle,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    'Заметки и фото с уроков (${stories.length})',
                    style: TextStyle(
                      fontSize: 12,
                      color: context.inkSubtle,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            ],
          ] else if (_segment == 1) ...[
            if (homeworks.isEmpty)
              const EmptyStateIllustration(
                title: 'Домашних заданий пока нет',
                subtitle: 'Новые задания от преподавателя появятся здесь.',
              )
            else
              Builder(builder: (_) {
                final doneCnt = homeworks
                    .where(
                        (h) => h.status == 'submitted' || h.status == 'graded')
                    .length;
                final filteredHw = _hwFilter == 'all'
                    ? homeworks
                    : homeworks.where((h) => h.status == _hwFilter).toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            s.tr3('Домашние задания (сдача)',
                                'Вазифаҳои хонагӣ', 'Homework submissions'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$doneCnt/${homeworks.length}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: context.accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(LiniyaRadii.pill),
                      child: LinearProgressIndicator(
                        value: (doneCnt / homeworks.length).clamp(0.0, 1.0),
                        minHeight: 6,
                        color: context.accent,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final item in [
                            ('all', s.all),
                            (
                              'assigned',
                              s.tr3('К сдаче', 'Супоридан', 'To do')
                            ),
                            (
                              'submitted',
                              s.tr3('На проверке', 'Дар санҷиш', 'Submitted')
                            ),
                            ('graded', s.tr3('Проверено', 'Санҷида', 'Graded')),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  item.$2,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: _hwFilter == item.$1,
                                showCheckmark: false,
                                onSelected: (_) =>
                                    setState(() => _hwFilter = item.$1),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (filteredHw.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            s.tr3(
                              'Заданий с таким статусом нет.',
                              'Вазифа бо ин мақом нест.',
                              'No homework in this filter.',
                            ),
                          ),
                        ),
                      )
                    else
                      PaginatedSection(
                        items: filteredHw,
                        resetKey: _hwFilter,
                        itemBuilder: (context, hw, _) {
                          final st = _hwStatusStyle(hw.status, s);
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
                                        Expanded(
                                          child: Text(
                                            '${hw.subject} · ${hw.topic}',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: cs.onSurface,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: st.$2,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            st.$1,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: st.$3,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${hw.description} · ${hw.dueLabel}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: context.inkSubtle,
                                      ),
                                    ),
                                    if (hw.answerText.isNotEmpty ||
                                        hw.attachmentLabel.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: context.altSurface,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            if (hw.answerText.isNotEmpty)
                                              Text(
                                                hw.answerText,
                                                style: const TextStyle(
                                                    fontSize: 12),
                                              ),
                                            if (hw.attachmentLabel.isNotEmpty)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    top: 4),
                                                child: Row(
                                                  children: [
                                                    const Icon(
                                                        Icons.attach_file,
                                                        size: 14),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      hw.attachmentLabel,
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    if (hw.grade != null ||
                                        hw.teacherFeedback.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        '${hw.grade != null ? '${s.gradeLabel}: ${hw.grade}/${hw.maxGrade}' : ''}'
                                        '${hw.grade != null && hw.teacherFeedback.isNotEmpty ? ' · ' : ''}'
                                        '${hw.teacherFeedback}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: context.successFg,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: OutlinedButton.icon(
                                        onPressed: () async {
                                          final messenger =
                                              ScaffoldMessenger.of(context);
                                          final ok =
                                              await showSubmitHomeworkDialog(
                                            context,
                                            widget.appState,
                                            hw,
                                          );
                                          if (ok == true && mounted) {
                                            messenger.showSnackBar(
                                              SnackBar(
                                                content: Text(s.tr3(
                                                    'Домашнее задание отправлено',
                                                    'Вазифа фиристода шуд',
                                                    'Homework submitted')),
                                              ),
                                            );
                                          }
                                        },
                                        icon: const Icon(
                                            Icons.upload_file_outlined,
                                            size: 16),
                                        label: Text(
                                          hw.status == 'assigned' ||
                                                  hw.status == 'needs_revision'
                                              ? s.tr3(
                                                  'Сдать ДЗ',
                                                  'Супоридани вазифа',
                                                  'Submit HW')
                                              : s.tr3(
                                                  'Обновить ответ',
                                                  'Навсозии ҷавоб',
                                                  'Update answer'),
                                        ),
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
                );
              }),
          ] else ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final item in const [
                    ('all', 'Все'),
                    ('pdf', 'PDF'),
                    ('slides', 'Презентации'),
                    ('video', 'Видео'),
                    ('plan', 'Планы'),
                    ('text', 'Тексты'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(item.$2),
                        selected: _kind == item.$1,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _kind = item.$1),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (filteredMats.isEmpty)
              const EmptyStateIllustration(
                title: 'Материалов нет',
                subtitle:
                    'Преподаватель ещё не загрузил файлы в эту категорию.',
              )
            else
              PaginatedSection(
                items: filteredMats,
                resetKey: _kind,
                itemBuilder: (context, m, _) {
                  final isRead = readIds.contains(m.id);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        onTap: () => showMaterialPreviewSheet(
                          context,
                          m,
                          onOpened: () => widget.appState.markMaterialRead(m.id),
                        ),
                        leading: CircleAvatar(
                          backgroundColor:
                              isRead ? context.successBg : context.infoBg,
                          child: Icon(
                            _iconForKind(m.kind),
                            color: isRead ? context.successFg : context.infoFg,
                          ),
                        ),
                        title: Text(
                          m.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.urlOrSize),
                            if (isRead)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  'Изучено ✓',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: context.successFg,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        trailing: const Icon(Icons.open_in_new, size: 18),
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

class _StudentTestsTab extends StatelessWidget {
  const _StudentTestsTab({required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final tests = appState.tests;

    return RefreshIndicator(
      onRefresh: appState.refreshStudentWorkspace,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          SummaryPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Домашние тесты',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: context.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Проходите тесты с автопроверкой и зарабатывайте до +30 монет',
                  style: TextStyle(fontSize: 12, color: context.inkSubtle),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (tests.isEmpty)
            const EmptyStateIllustration(
              title: 'Тестов пока нет',
              subtitle:
                  'Как только преподаватель опубликует тест, он появится здесь.',
            )
          else
            PaginatedSection(
              items: tests,
              itemBuilder: (context, t, _) {
              final res = appState.testResultFor(t.id);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: res != null
                          ? context.successBg
                          : context.infoBg,
                      child: Icon(
                        res != null
                            ? Icons.verified_outlined
                            : Icons.quiz_outlined,
                        color: res != null
                            ? context.successFg
                            : context.infoFg,
                      ),
                    ),
                    title: Text(
                      t.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      res != null
                          ? 'Пройден: ${res.scorePct}% (+${res.earnedCoins} б.)'
                          : '${t.questions.length} вопросов · ${t.timeLimitMin} мин',
                      style: TextStyle(
                        color: res != null ? context.successFg : null,
                        fontWeight:
                            res != null ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    trailing: res != null
                        ? OutlinedButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => TestRunnerScreen(
                                  appState: appState,
                                  test: t,
                                  allowTeacherKeyToggle: false,
                                ),
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            child: const Text('Разбор'),
                          )
                        : ElevatedButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => TestRunnerScreen(
                                  appState: appState,
                                  test: t,
                                  allowTeacherKeyToggle: false,
                                ),
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            child: Text(s.startTestPreview),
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

class _StudentRewardsTab extends StatefulWidget {
  const _StudentRewardsTab({required this.appState});

  final AppState appState;

  @override
  State<_StudentRewardsTab> createState() => _StudentRewardsTabState();
}

class _StudentRewardsTabState extends State<_StudentRewardsTab> {
  int? _redeemingId;
  int _section = 0; // 0 = Витрина и бейджи, 1 = Рейтинг и история

  IconData _badgeIcon(String name) {
    switch (name) {
      case 'fire':
        return Icons.local_fire_department_outlined;
      case 'code':
        return Icons.code_rounded;
      case 'quiz':
        return Icons.quiz_outlined;
      default:
        return Icons.emoji_events_outlined;
    }
  }

  Future<void> _redeem(RewardItem item) async {
    final s = L10n.of(context);
    setState(() => _redeemingId = item.id);
    try {
      final res = await widget.appState.redeemReward(item.id);
      HapticFeedback.mediumImpact();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Награда «${res.title}» оформлена! Заберите у администратора.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              formatUserError(e, s),
              style: const TextStyle(color: Colors.white),
            ),
            backgroundColor: LiniyaColors.red700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _redeemingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final dash = widget.appState.studentDashboard;
    final coins = dash?.coins ?? 0;
    final effectiveXp = widget.appState.effectiveStudentXp;
    final badges = widget.appState.studentBadges;
    final rewards = widget.appState.rewards;
    final history = widget.appState.studentPointHistory;

    return RefreshIndicator(
      onRefresh: widget.appState.refreshStudentWorkspace,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          SummaryPanel(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Доступный баланс',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.inkSubtle,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$coins б.',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: context.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Обменивайте монеты на мерч, скидки и привилегии',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.inkSubtle,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.warningBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.stars_rounded,
                    color: context.warningFg,
                    size: 30,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: [
              ButtonSegment(
                value: 0,
                label: Text(
                  s.tr3('Витрина', 'Намоишгоҳ', 'Shop'),
                  key: const Key('rewards-segment-shop'),
                ),
                icon: const Icon(Icons.card_giftcard_outlined, size: 17),
              ),
              ButtonSegment(
                value: 1,
                label: Text(
                  s.tr3('Рейтинг и история', 'Рейтинг ва таърих', 'Leaderboard'),
                  key: const Key('rewards-segment-rating'),
                ),
                icon: const Icon(Icons.leaderboard_outlined, size: 17),
              ),
            ],
            selected: {_section},
            onSelectionChanged: (sel) => setState(() => _section = sel.first),
          ),
          if (_section == 0) ...[
          if (badges.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Достижения',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 126,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: badges.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final b = badges[i];
                  return SizedBox(
                    width: 170,
                    child: Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          showBadgeCertificateSheet(
                            context,
                            badge: b,
                            studentName:
                                widget.appState.studentDashboard?.studentName ??
                                    'Ученик',
                            icon: _badgeIcon(b.iconName),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    _badgeIcon(b.iconName),
                                    color: b.unlocked
                                        ? context.accent
                                        : context.inkSubtle,
                                    size: 20,
                                  ),
                                  const Spacer(),
                                  if (b.unlocked)
                                    Icon(
                                      Icons.verified,
                                      color: context.accent,
                                      size: 16,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                b.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurface,
                                ),
                              ),
                              Text(
                                b.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: context.inkSubtle,
                                ),
                              ),
                              const Spacer(),
                              ClipRRect(
                                borderRadius:
                                    BorderRadius.circular(LiniyaRadii.pill),
                                child: LinearProgressIndicator(
                                  value: b.progress,
                                  minHeight: 4,
                                  backgroundColor: context.altSurface,
                                  color: context.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Витрина наград',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          if (rewards.isEmpty)
            const EmptyStateIllustration(
              title: 'Витрина пока пуста',
              subtitle: 'Учебный центр скоро добавит награды за баллы.',
            )
          else
            PaginatedSection(
              items: rewards,
              itemBuilder: (context, r, _) {
              final canAfford = coins >= r.costCoins;
              final available = !r.redeemed && r.stock > 0 && canAfford;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: r.redeemed
                                ? context.successBg
                                : context.warningBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: context.hairline),
                          ),
                          child: r.redeemed
                              ? const CheckPop(size: 26)
                              : _rewardImage(context, r.category),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.title,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                r.description,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.inkSubtle,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${r.costCoins} б. · Остаток: ${r.stock} шт.',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: context.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 114,
                          child: r.redeemed
                              ? OutlinedButton(
                                  onPressed: () {
                                    final sid =
                                        widget.appState.session?.studentId ??
                                            101;
                                    showQrPassSheet(
                                      context,
                                      studentName: widget.appState
                                              .studentDashboard?.studentName ??
                                          'Ученик',
                                      groupName: r.title,
                                      qrToken: 'LINIYA-PRIZE-${r.id}-$sid',
                                    );
                                  },
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    textStyle: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  child: const Text('Получено'),
                                )
                              : ElevatedButton(
                                  onPressed:
                                      (!available || _redeemingId == r.id)
                                          ? null
                                          : () => _redeem(r),
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size(0, 38),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    textStyle: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  child: _redeemingId == r.id
                                      ? SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: cs.onPrimary,
                                          ),
                                        )
                                      : const Text('Обменять'),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
            ),
          ] else ...[
          if (dash != null) ...[
            const SizedBox(height: 14),
            LeaderboardCard(
              title: s.tr3(
                'Рейтинг группы · ${dash.groupName}',
                'Рейтинги гурӯҳ · ${dash.groupName}',
                'Group Leaderboard · ${dash.groupName}',
              ),
              entries: [
                const LeaderboardEntry(
                  name: 'Зарина Н.',
                  xp: 560,
                ),
                const LeaderboardEntry(
                  name: 'Мадина С.',
                  xp: 480,
                ),
                LeaderboardEntry(
                  name: '${dash.studentName} (${s.tr3('Вы', 'Шумо', 'You')})',
                  xp: effectiveXp,
                  isSelf: true,
                ),
                const LeaderboardEntry(
                  name: 'Фаррух К.',
                  xp: 310,
                ),
                const LeaderboardEntry(
                  name: 'Сиёвуш Д.',
                  xp: 240,
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'История начислений и списаний',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          if (history.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Операций с баллами пока не было.'),
              ),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: PaginatedSection(
                  items: history,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, h, _) {
                    final positive = h.delta >= 0;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: positive
                            ? context.successBg
                            : context.warningBg,
                        child: Icon(
                          positive ? Icons.add : Icons.remove,
                          color: positive
                              ? context.successFg
                              : context.warningFg,
                          size: 18,
                        ),
                      ),
                      title: Text(
                        h.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${h.reason} · ${h.dateLabel}${h.expiresLabel != null ? ' · ${h.expiresLabel}' : ''}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Text(
                        '${positive ? '+' : ''}${h.delta} б.',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: positive
                              ? context.successFg
                              : context.warningFg,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Картинки витрины наград по категории (Noto Emoji, Apache 2.0; см. assets/images/LICENSES.md).
const Map<String, String> _kRewardImages = {
  'merch': 'assets/images/reward_merch.png',
  'discount': 'assets/images/reward_discount.png',
  'privilege': 'assets/images/reward_privilege.png',
};

/// Иллюстрация награды; при неизвестной категории или отсутствии файла — иконка.
Widget _rewardImage(BuildContext context, String category) {
  final path = _kRewardImages[category];
  if (path == null) {
    return Icon(Icons.card_giftcard_outlined, color: context.warningFg);
  }
  return Image.asset(
    path,
    width: 40,
    height: 40,
    filterQuality: FilterQuality.medium,
    errorBuilder: (_, __, ___) => Icon(
      Icons.card_giftcard_outlined,
      color: context.warningFg,
    ),
  );
}

