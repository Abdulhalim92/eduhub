import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/role_models.dart';
import '../../data/models/teaching_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../core/journal/group_stats.dart';
import 'center_switcher.dart';
import 'group_card.dart';
import 'group_course_widgets.dart';
import 'group_detail_widgets.dart';
import 'group_gradebook_screen.dart';
import 'group_points_batch_sheet.dart';
import 'lesson_journal_screen.dart';
import 'student_card_screen.dart';
import 'teacher_header_parts.dart';
import 'teacher_search_field.dart';
import 'teacher_tabs.dart';

/// Вкладка «Группы»: назначенные группы и замены, поиск, ростер (без телефонов/долгов), бюджет баллов и материалы (LRN-TCH-030, LRN-TCH-040).
class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key, required this.appState, this.shell});

  final AppState appState;

  /// Контроллер вкладок: нужен, чтобы из карточки группы перейти в «Материалы».
  final TabbedShellController? shell;

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  String _query = '';
  String _filter = 'all'; // all | own | sub

  /// null = все мои центры; по умолчанию — текущий центр.
  late int? _centerId = widget.appState.session?.tenantId;
  List<CenterGroups>? _across;
  bool _loading = false;
  int _request = 0;

  int get _currentId => widget.appState.session?.tenantId ?? 0;
  bool get _isCurrent => _centerId == _currentId;

  @override
  void initState() {
    super.initState();
    if (!_isCurrent) _loadAcross();
  }

  Future<void> _loadAcross({bool force = false}) async {
    final ticket = ++_request;
    setState(() => _loading = true);
    final data =
        await widget.appState.teaching.groupsAcrossCenters(force: force);
    if (!mounted || ticket != _request) return;
    setState(() {
      _across = data;
      _loading = false;
    });
  }

  void _pickCenter(int? id) {
    setState(() {
      _centerId = id;
      _filter = 'all';
    });
    if (!_isCurrent) _loadAcross();
  }

  /// Строки списка: группа вместе с центром, которому она принадлежит.
  List<({int centerId, String centerName, TeacherGroup group})> _rows() {
    if (_isCurrent) {
      final name = widget.appState.session?.tenantName ?? '';
      return [
        for (final g in widget.appState.groups)
          (centerId: _currentId, centerName: name, group: g),
      ];
    }
    return [
      for (final c in _across ?? const <CenterGroups>[])
        if (_centerId == null || c.centerId == _centerId)
          for (final g in c.groups)
            (centerId: c.centerId, centerName: c.centerName, group: g),
    ];
  }

  Future<void> _open(int centerId, TeacherGroup g) async {
    final app = widget.appState;
    if (centerId == _currentId) {
      await pushInTab<void>(
        context,
        (_) => GroupDetailScreen(appState: app, group: g, shell: widget.shell),
      );
      return;
    }
    // Смена центра пересобирает оболочку и этот экран: навигатор и контроллер
    // вкладок берём заранее; карточка открывается во вкладке новой оболочки,
    // поэтому нижнее меню остаётся видно.
    final nav = Navigator.of(context, rootNavigator: true);
    final shell = widget.shell;
    await switchCenterWithFeedback(context, app, centerId);
    if (app.session?.tenantId != centerId) return;
    // Новая оболочка подключает контроллер вкладок в первом кадре.
    await WidgetsBinding.instance.endOfFrame;
    shell?.goTo(kTeacherTabGroups);
    GroupDetailScreen detail() =>
        GroupDetailScreen(appState: app, group: g, shell: shell);
    final pushed = shell?.push<void>((_) => detail());
    if (pushed != null) {
      await pushed;
      return;
    }
    await nav.push(MaterialPageRoute<void>(builder: (_) => detail()));
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final centers = widget.appState.centersForRole('teacher');
    final rows = _rows();
    final filtered = rows.where((r) {
      final g = r.group;
      if (_filter == 'own' && g.isSubstitution) return false;
      if (_filter == 'sub' && !g.isSubstitution) return false;
      if (_query.trim().isEmpty) return true;
      final q = _query.trim().toLowerCase();
      return g.name.toLowerCase().contains(q) ||
          g.course.toLowerCase().contains(q) ||
          g.branch.toLowerCase().contains(q);
    }).toList();
    final failed = [
      for (final c in _across ?? const <CenterGroups>[])
        if (!_isCurrent &&
            c.error != null &&
            (_centerId == null || c.centerId == _centerId))
          c.centerName,
    ];
    final sessionCenter = widget.appState.session?.tenantName ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiniyaMintHeader(
          title: s.tabGroups,
          subtitleWidget: TeacherCenterSubtitle(appState: widget.appState),
          actions: [
            TeacherHeaderActions(
                appState: widget.appState, shell: widget.shell),
          ],
          extra: TeacherSearchField(
            hint: s.groupsSearchHint,
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              await widget.appState.refreshTeacherWorkspace();
              if (!_isCurrent) await _loadAcross(force: true);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              children: [
                if (centers.length > 1) ...[
                  DropdownButtonFormField<int?>(
                    key: const Key('groupsCenterFilter'),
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
                    onChanged: _pickCenter,
                  ),
                  const SizedBox(height: 10),
                ],
                LiniyaPillChipRow(chips: [
                  LiniyaPillChip(
                    key: const Key('groupsFilter-all'),
                    label: s.groupsFilterAll(rows.length),
                    selected: _filter == 'all',
                    onTap: () => setState(() => _filter = 'all'),
                  ),
                  LiniyaPillChip(
                    key: const Key('groupsFilter-own'),
                    label: s.groupsFilterOwn(
                        rows.where((r) => !r.group.isSubstitution).length),
                    selected: _filter == 'own',
                    onTap: () => setState(() => _filter = 'own'),
                  ),
                  LiniyaPillChip(
                    key: const Key('groupsFilter-sub'),
                    label: s.groupsFilterSub(
                        rows.where((r) => r.group.isSubstitution).length),
                    selected: _filter == 'sub',
                    onTap: () => setState(() => _filter = 'sub'),
                  ),
                ]),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.groupsMineTitle(filtered.length),
                        key: const Key('groupsMineTitle'),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: context.ink,
                        ),
                      ),
                    ),
                    Text(
                      _centerId == null
                          ? s.allMyCenters
                          : (_isCurrent
                              ? sessionCenter
                              : (centers
                                      .where((c) => c.tenantId == _centerId)
                                      .map((c) => c.tenantName)
                                      .firstOrNull ??
                                  '')),
                      style: TextStyle(fontSize: 13, color: context.inkSubtle),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (failed.isNotEmpty) ...[
                  Text(
                    s.groupsLoadFailed(failed.join(', ')),
                    key: const Key('groupsLoadFailed'),
                    style: TextStyle(color: context.dangerFg, fontSize: 13),
                  ),
                  TextButton(
                    onPressed: () => _loadAcross(force: true),
                    child: Text(s.retry),
                  ),
                ],
                if (_loading && !_isCurrent && _across == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (filtered.isEmpty)
                  EmptyState(
                    key: const Key('groupsEmpty'),
                    scene:
                        rows.isEmpty ? EmptyScene.book : EmptyScene.magnifier,
                    title: s.groupsNotFound,
                    hint:
                        rows.isEmpty ? s.groupsNoneAssigned : s.groupsTryReset,
                  )
                else ...[
                  PaginatedSection<
                      ({int centerId, String centerName, TeacherGroup group})>(
                    items: filtered,
                    resetKey: '$_filter|${_query.trim()}|$_centerId',
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, r, _) => TeacherGroupCard(
                      appState: widget.appState,
                      group: r.group,
                      centerName: _centerId == null ? r.centerName : null,
                      showAttendance: r.centerId == _currentId,
                      onTap: () => _open(r.centerId, r.group),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.groupsFooter,
                    style: TextStyle(fontSize: 12, color: context.inkSubtle),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Детали группы: обложка курса, бюджет баллов с историей, материалы с предпросмотром и ростер с быстрым начислением баллов.
class GroupDetailScreen extends StatefulWidget {
  const GroupDetailScreen({
    super.key,
    required this.appState,
    required this.group,
    this.shell,
  });

  final AppState appState;
  final TeacherGroup group;
  final TabbedShellController? shell;

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  PointBudget? _budget;
  List<PointTransaction> _transactions = const [];
  int _section = 0; // 0 = Ученики, 1 = Уроки и ДЗ, 2 = Лента
  bool _loading = true;
  String? _loadError;

  /// Проведённые занятия группы для посещаемости учеников; null — ещё грузятся
  /// или не загрузились ([_historyFailed]).
  List<LessonDetail>? _history;
  bool _historyFailed = false;
  bool _openingJournal = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadHistory();
  }

  Future<void> _loadHistory({bool force = false}) async {
    try {
      final h =
          await widget.appState.loadGroupHistory(widget.group.id, force: force);
      if (!mounted) return;
      setState(() {
        _history = h;
        _historyFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _historyFailed = true);
    }
  }

  /// Журнал ближайшего занятия группы (идущего, сегодняшнего или последнего).
  Future<void> _openJournal(TeacherGroup g) async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final slot = pickJournalSlot(widget.appState.slots, g.id, DateTime.now());
    if (slot == null) {
      messenger
          .showSnackBar(SnackBar(content: Text(s.groupNoLessonForJournal)));
      return;
    }
    setState(() => _openingJournal = true);
    try {
      final detail = await widget.appState.openOrLoadLesson(slot);
      if (!mounted) return;
      await pushInTab<void>(
        context,
        (_) => LessonJournalScreen(
          appState: widget.appState,
          initialDetail: detail,
          groupName: slot.groupName,
          courseName: slot.courseName,
          gradeScale: g.gradeScale,
        ),
      );
      if (mounted) _loadHistory(force: true);
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text(formatUserError(e, widget.appState.strings))));
    } finally {
      if (mounted) setState(() => _openingJournal = false);
    }
  }

  void _openGradebook(TeacherGroup g) {
    pushInTab<void>(
      context,
      (_) => GroupGradebookScreen(
          appState: widget.appState, group: g, history: _history),
    );
  }

  void _openStudent(TeacherGroup g, GroupStudent st) {
    pushInTab<void>(
      context,
      (_) => StudentCardScreen(
        appState: widget.appState,
        group: g,
        student: st,
        history: _history,
      ),
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      PointBudget? budget;
      try {
        budget = await widget.appState.getPointBudget(widget.group.id);
      } catch (_) {
        // Бюджет может быть ещё не настроен администратором центра
      }
      final transactions =
          await widget.appState.listPointTransactions(widget.group.id);
      if (mounted) {
        setState(() {
          _budget = budget;
          _transactions = transactions;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = formatUserError(e, widget.appState.strings);
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Материалы группы живут во вкладке «Материалы»: открываем её с фильтром по этой группе.
  void _openGroupMaterials(TeacherGroup g) {
    widget.appState.focusMaterialsOnGroup(g.id);
    final root = Navigator.of(context, rootNavigator: true);
    // Карточка группы открыта поверх оболочки (уведомление, другой центр): закрываем её.
    if (identical(Navigator.of(context), root)) {
      root.popUntil((r) => r.isFirst);
    }
    widget.shell?.goTo(kTeacherTabMaterials);
  }

  Future<void> _openPublishStoryDialog() async {
    final s = L10n.of(context);
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    var saving = false;
    String? err;

    final published = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(s.classStoryTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (err != null) ...[
                  Text(
                    err!,
                    style: TextStyle(color: ctx.dangerFg, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Заголовок',
                    hintText: 'Например: Итоги недели по теме «Функции»',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  minLines: 3,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Сообщение для группы и родителей',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: Text(s.cancel),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDlgState(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        await widget.appState.publishClassStory(
                          groupId: widget.group.id,
                          title: titleCtrl.text,
                          body: bodyCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlgState(() {
                          saving = false;
                          err = formatUserError(e, s);
                        });
                      }
                    },
              child: const Text('Опубликовать'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    bodyCtrl.dispose();
    if (published == true && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('История опубликована в ленте группы')),
      );
    }
  }

  Future<void> _openReviewHomeworkDialog(HomeworkItem hw) async {
    final s = L10n.of(context);
    final gradeCtrl = TextEditingController(
      text: hw.grade != null ? '${hw.grade}' : '${hw.maxGrade}',
    );
    final feedbackCtrl = TextEditingController(text: hw.teacherFeedback);
    var needsRevision = hw.status == 'needs_revision';
    var saving = false;
    String? err;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('ДЗ: ${hw.studentName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hw.topic,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13),
                ),
                if (hw.answerText.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ctx.altSurface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(hw.answerText,
                        style: const TextStyle(fontSize: 12)),
                  ),
                ],
                if (hw.attachmentLabel.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Chip(
                    avatar: const Icon(Icons.attach_file, size: 15),
                    label: Text(hw.attachmentLabel,
                        style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
                if (err != null) ...[
                  const SizedBox(height: 6),
                  Text(err!,
                      style: TextStyle(color: ctx.dangerFg, fontSize: 12)),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: gradeCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Оценка (0..${hw.maxGrade})',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: feedbackCtrl,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Комментарий ученику',
                  ),
                ),
                const SizedBox(height: 4),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: needsRevision,
                  title: const Text(
                    'Отправить на доработку',
                    style: TextStyle(fontSize: 13),
                  ),
                  onChanged: (v) =>
                      setDlgState(() => needsRevision = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: Text(s.cancel),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final grade = int.tryParse(gradeCtrl.text.trim()) ?? -1;
                      if (grade < 0 || grade > hw.maxGrade) {
                        setDlgState(
                            () => err = 'Оценка должна быть 0..${hw.maxGrade}');
                        return;
                      }
                      setDlgState(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        await widget.appState.reviewHomework(
                          homeworkId: hw.id,
                          grade: grade,
                          feedback: feedbackCtrl.text,
                          needsRevision: needsRevision,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDlgState(() {
                          saving = false;
                          err = formatUserError(e, s);
                        });
                      }
                    },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    gradeCtrl.dispose();
    feedbackCtrl.dispose();
    if (saved == true && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Домашнее задание проверено')),
      );
    }
  }

  Future<void> _grantBatchSheet() async {
    final s = L10n.of(context);
    final budget = _budget;
    if (budget == null) return;
    final students = widget.group.students;
    final result = await showGroupPointsBatchSheet(
      context,
      appState: widget.appState,
      groupId: widget.group.id,
      students: students,
      budget: budget,
    );
    if (result == null) return;
    await _load();
    if (!mounted) return;
    final after = _budget?.remaining ?? result.remaining ?? budget.remaining;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.queued
            ? s.queuedPointsOffline
            : s.batchGranted(students.length, budget.remaining - after, after)),
      ),
    );
  }

  Future<void> _grantPointsSheet(GroupStudent student) async {
    final s = L10n.of(context);
    final result = await showModalBottomSheet<GrantPointsResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _GroupGrantPointsSheet(
        appState: widget.appState,
        groupId: widget.group.id,
        student: student,
        budget: _budget,
        strings: s,
      ),
    );
    if (result != null) {
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.queued
                  ? '${s.queuedPointsOffline} (${student.name})'
                  : 'Баллы начислены (${student.name}). Остаток бюджета: ${result.remaining}',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final currentGroups = widget.appState.groups
        .where((item) => item.id == widget.group.id)
        .toList();
    final g = currentGroups.isNotEmpty ? currentGroups.first : widget.group;

    final budgetRatio = (_budget != null && _budget!.amount > 0)
        ? (_budget!.remaining / _budget!.amount).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: g.name,
            subtitle:
                s.groupSubtitle(widget.appState.session?.tenantName ?? ''),
            onBack: () => Navigator.of(context).maybePop(),
            extra: GroupHeaderInfo(group: g),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: () async {
                      await _load();
                      await _loadHistory(force: true);
                    },
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                      children: [
                        GroupActionButtons(
                          busy: _openingJournal,
                          onOpenJournal: () => _openJournal(g),
                          onOpenGrades: () => _openGradebook(g),
                        ),
                        if (_loadError != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: context.dangerBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: context.dangerFg.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: context.dangerFg,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _loadError!,
                                    style: TextStyle(
                                      color: context.dangerFg,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _load,
                                  child: Text(s.retry),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        GroupCourseCard(appState: widget.appState, group: g),
                        const SizedBox(height: 14),
                        SegmentedButton<int>(
                          segments: [
                            ButtonSegment<int>(
                              value: 0,
                              icon: const Icon(Icons.people_outline, size: 17),
                              label: Text(
                                s.tr3('Ученики', 'Донишҷӯён', 'Students'),
                                key: const Key('group-segment-roster'),
                              ),
                            ),
                            ButtonSegment<int>(
                              value: 1,
                              icon: const Icon(Icons.menu_book_outlined,
                                  size: 17),
                              label: Text(
                                s.tr3('Уроки и ДЗ', 'Мавод ва ДЗ',
                                    'Materials & HW'),
                                key: const Key('group-segment-work'),
                              ),
                            ),
                            ButtonSegment<int>(
                              value: 2,
                              icon: const Icon(Icons.dynamic_feed_outlined,
                                  size: 17),
                              label: Text(
                                s.tr3('Лента', 'Лента', 'Stories'),
                                key: const Key('group-segment-stories'),
                              ),
                            ),
                          ],
                          selected: {_section},
                          onSelectionChanged: (sel) =>
                              setState(() => _section = sel.first),
                        ),
                        if (_section == 0) ...[
                          if (_budget != null) ...[
                            const SizedBox(height: 12),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            '${s.budgetLabel} (${_budget!.period == 'week' ? 'неделя' : 'месяц'})',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: cs.onSurface,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${_budget!.remaining} / ${_budget!.amount}',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: context.successFg,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(5),
                                      child: LinearProgressIndicator(
                                        value: budgetRatio,
                                        minHeight: 8,
                                        backgroundColor: context.hairline,
                                        color: context.accent,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Потрачено: ${_budget!.spent} б. · Остаток: ${_budget!.remaining} б.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: context.inkSubtle,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: OutlinedButton.icon(
                                        key: const Key('batchGrantButton'),
                                        onPressed: g.students.isEmpty ||
                                                _budget!.remaining <= 0
                                            ? null
                                            : _grantBatchSheet,
                                        icon: const Icon(
                                            Icons.groups_2_outlined,
                                            size: 18),
                                        label: Text(s.batchGrantAction),
                                      ),
                                    ),
                                    if (_budget!.remaining <= 0)
                                      Text(
                                        s.limitExhausted,
                                        key: const Key('limitExhausted'),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: context.dangerFg,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  s.studentsHeader(g.students.length),
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                              Text(
                                s.attendancePeriodNote,
                                style: TextStyle(
                                    fontSize: 13, color: context.inkSubtle),
                              ),
                            ],
                          ),
                          if (_historyFailed) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    s.historyLoadFailed,
                                    key: const Key('groupHistoryFailed'),
                                    style: TextStyle(
                                        fontSize: 12, color: context.dangerFg),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => _loadHistory(force: true),
                                  child: Text(s.retry),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 4),
                          Text(
                            s.privacyHint,
                            style: TextStyle(
                              fontSize: 12,
                              color: context.inkSubtle,
                            ),
                          ),
                          const SizedBox(height: 8),
                          PaginatedSection<GroupStudent>(
                            items: g.students,
                            resetKey: g.id,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, student, _) =>
                                GroupRosterRow(
                              student: student,
                              attendancePct:
                                  rosterAttendance(_history, student),
                              onTap: () => _openStudent(g, student),
                              onGrantPoints: () => _grantPointsSheet(student),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'История начисления баллов',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Card(
                            child: _transactions.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                      'Начислений баллов по этой группе пока не было',
                                      style:
                                          TextStyle(color: context.inkSubtle),
                                    ),
                                  )
                                : Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    child: PaginatedSection(
                                      items: _transactions,
                                      resetKey: g.id,
                                      separatorBuilder: (_, __) =>
                                          const Divider(height: 1),
                                      itemBuilder: (context, tx, _) => ListTile(
                                        leading: CircleAvatar(
                                          backgroundColor: context.successBg,
                                          child: Icon(
                                            Icons.add_task,
                                            color: context.successFg,
                                            size: 18,
                                          ),
                                        ),
                                        title: Text(
                                          tx.studentName,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        subtitle: Text(
                                          tx.reason,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        trailing: Text(
                                          '+${tx.amount} б.',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: context.successFg,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                        ] else if (_section == 1) ...[
                          const SizedBox(height: 12),
                          GroupMaterialsLink(
                            groupName: g.name,
                            course: g.course,
                            hasCourse: g.hasCourse,
                            onOpen: widget.shell == null
                                ? null
                                : () => _openGroupMaterials(g),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            s.homeworkCheckTitle,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Builder(
                            builder: (_) {
                              final hws = widget.appState.homeworks
                                  .where((h) => h.groupId == g.id)
                                  .toList();
                              if (hws.isEmpty) {
                                return const Card(
                                  child: Padding(
                                    padding: EdgeInsets.all(14),
                                    child: Text(
                                        'Сданных домашних заданий пока нет.'),
                                  ),
                                );
                              }
                              return Column(
                                children: hws.map((hw) {
                                  final statusLabel = switch (hw.status) {
                                    'submitted' => 'Сдано на проверку',
                                    'graded' => 'Оценка: ${hw.grade ?? '-'}',
                                    'needs_revision' => 'На доработке',
                                    _ => 'Назначено',
                                  };
                                  final badgeBg = switch (hw.status) {
                                    'submitted' => context.warningBg,
                                    'graded' => context.successBg,
                                    'needs_revision' => context.dangerBg,
                                    _ => context.altSurface,
                                  };
                                  final badgeFg = switch (hw.status) {
                                    'submitted' => context.warningFg,
                                    'graded' => context.successFg,
                                    'needs_revision' => context.dangerFg,
                                    _ => context.inkSubtle,
                                  };
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Card(
                                      child: ListTile(
                                        title: Text(
                                          '${hw.studentName} · ${hw.topic}',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        subtitle: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const SizedBox(height: 3),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: badgeBg,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                statusLabel,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: badgeFg,
                                                ),
                                              ),
                                            ),
                                            if (hw.answerText.isNotEmpty) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                hw.answerText,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 12),
                                              ),
                                            ],
                                          ],
                                        ),
                                        trailing: OutlinedButton(
                                          onPressed: () =>
                                              _openReviewHomeworkDialog(hw),
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(0, 34),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10),
                                          ),
                                          child: Text(
                                            hw.status == 'graded'
                                                ? 'Изменить'
                                                : 'Проверить',
                                            style:
                                                const TextStyle(fontSize: 12),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              );
                            },
                          ),
                        ] else ...[
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                s.classStoryTitle,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurface,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _openPublishStoryDialog,
                                icon: const Icon(Icons.add_comment_outlined,
                                    size: 18),
                                label: const Text('Опубликовать'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Builder(
                            builder: (_) {
                              final stories = widget.appState.classStories
                                  .where((p) => p.groupId == g.id)
                                  .toList();
                              if (stories.isEmpty) {
                                return const Card(
                                  child: Padding(
                                    padding: EdgeInsets.all(14),
                                    child: Text(
                                        'Историй урока по этой группе пока нет.'),
                                  ),
                                );
                              }
                              return Column(
                                children: stories
                                    .map(
                                      (p) => Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 8),
                                        child: ClassStoryCard(
                                          post: p,
                                          onToggleLike: () async {
                                            await widget.appState
                                                .toggleStoryReaction(p.id);
                                            if (mounted) setState(() {});
                                          },
                                        ),
                                      ),
                                    )
                                    .toList(),
                              );
                            },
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

class _GroupGrantPointsSheet extends StatefulWidget {
  const _GroupGrantPointsSheet({
    required this.appState,
    required this.groupId,
    required this.student,
    required this.budget,
    required this.strings,
  });

  final AppState appState;
  final int groupId;
  final GroupStudent student;
  final PointBudget? budget;
  final AppStrings strings;

  @override
  State<_GroupGrantPointsSheet> createState() => _GroupGrantPointsSheetState();
}

class _GroupGrantPointsSheetState extends State<_GroupGrantPointsSheet> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _reasonCtrl;
  String? _localErr;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(text: '25');
    _reasonCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${s.grantPointsTitle}: ${widget.student.name}',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          if (widget.budget != null) ...[
            const SizedBox(height: 4),
            Text(
              'Остаток бюджета: ${widget.budget!.remaining} / ${widget.budget!.amount}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.successFg,
              ),
            ),
          ],
          if (_localErr != null) ...[
            const SizedBox(height: 8),
            Text(
              _localErr!,
              style: TextStyle(
                fontSize: 13,
                color: context.dangerFg,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _amountCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: s.pointsAmount),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _reasonCtrl,
            decoration: InputDecoration(
              labelText: s.pointsReason,
              hintText: 'Активное участие и решение задачи',
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _submitting
                ? null
                : () async {
                    final amount = int.tryParse(_amountCtrl.text.trim()) ?? 0;
                    final reason = _reasonCtrl.text.trim();
                    if (amount < 1 || amount > 10000) {
                      setState(() => _localErr = 'От 1 до 10 000 баллов');
                      return;
                    }
                    if (reason.runes.length < 5) {
                      setState(
                        () =>
                            _localErr = 'Укажите причину (минимум 5 символов)',
                      );
                      return;
                    }
                    final b = widget.budget;
                    if (b != null && amount > b.remaining) {
                      setState(() =>
                          _localErr = s.amountOverRemaining(b.remaining));
                      return;
                    }
                    setState(() {
                      _submitting = true;
                      _localErr = null;
                    });
                    try {
                      final result = await widget.appState.grantPoints(
                        groupId: widget.groupId,
                        studentId: widget.student.id,
                        amount: amount,
                        reason: reason,
                      );
                      if (context.mounted) Navigator.pop(context, result);
                    } catch (e) {
                      if (mounted) {
                        setState(() {
                          _submitting = false;
                          _localErr = formatUserError(e, s);
                        });
                      }
                    }
                  },
            child: _submitting
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: cs.onPrimary,
                    ),
                  )
                : Text(s.grantPoints),
          ),
        ],
      ),
    );
  }
}
