import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'all_groups_screen.dart';

/// Вкладка «Группы»: назначенные группы и замены, поиск, ростер (без телефонов/долгов), бюджет баллов и материалы (LRN-TCH-030, LRN-TCH-040).
class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  String _query = '';
  String _filter = 'all'; // all | own | sub

  @override
  Widget build(BuildContext context) {
    final allGroups = widget.appState.groups;
    final filtered = allGroups.where((g) {
      if (_filter == 'own' && g.isSubstitution) return false;
      if (_filter == 'sub' && !g.isSubstitution) return false;
      if (_query.trim().isEmpty) return true;
      final q = _query.trim().toLowerCase();
      return g.name.toLowerCase().contains(q) ||
          g.course.toLowerCase().contains(q) ||
          g.branch.toLowerCase().contains(q);
    }).toList();

    return RefreshIndicator(
      onRefresh: widget.appState.refreshTeacherWorkspace,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AllGroupsEntryCard(appState: widget.appState),
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
              hintText: 'Поиск по группе, курсу или филиалу',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip('Все (${allGroups.length})', 'all'),
                const SizedBox(width: 8),
                _filterChip(
                  'Основные (${allGroups.where((g) => !g.isSubstitution).length})',
                  'own',
                ),
                const SizedBox(width: 8),
                _filterChip(
                  'Замены (${allGroups.where((g) => g.isSubstitution).length})',
                  'sub',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            EmptyStateIllustration(
              title: 'Группы не найдены',
              subtitle: allGroups.isEmpty
                  ? 'Учебный центр ещё не назначил вам группы.'
                  : 'Попробуйте сбросить фильтр или изменить запрос.',
            )
          else
            PaginatedSection<TeacherGroup>(
              items: filtered,
              resetKey: '$_filter|${_query.trim()}',
              itemBuilder: (context, g, _) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildGroupCard(context, g),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    final cs = Theme.of(context).colorScheme;
    final selected = _filter == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? cs.onPrimary : cs.onSurface,
        ),
      ),
      selected: selected,
      selectedColor: cs.primary,
      backgroundColor: cs.surface,
      showCheckmark: false,
      onSelected: (_) => setState(() => _filter = value),
    );
  }

  Widget _buildGroupCard(BuildContext context, TeacherGroup g) {
    final cs = Theme.of(context).colorScheme;
    final occupancy =
        g.capacity > 0 ? (g.membersCount / g.capacity).clamp(0.0, 1.0) : 0.0;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(LiniyaRadii.card),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => GroupDetailScreen(
              appState: widget.appState,
              group: g,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SubjectBadge(subject: '${g.course} ${g.name}', size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            g.name,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                        if (g.isSubstitution)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: context.warningBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Замена',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: context.warningFg,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${g.course} · ${g.branch}',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.inkSubtle,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _pill(
                          context,
                          Icons.schedule,
                          '${g.scheduleLabel} · ${g.startTime}–${g.endTime}',
                        ),
                        _pill(
                          context,
                          Icons.people_outline,
                          '${g.membersCount}/${g.capacity}',
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LiniyaProgressBar(value: occupancy, height: 8),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                color: context.inkSubtle,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(BuildContext context, IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: context.altSurface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: context.hairline,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: context.infoFg,
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: context.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// Детали группы: обложка курса, бюджет баллов с историей, материалы с предпросмотром и ростер с быстрым начислением баллов.
class GroupDetailScreen extends StatefulWidget {
  const GroupDetailScreen({
    super.key,
    required this.appState,
    required this.group,
  });

  final AppState appState;
  final TeacherGroup group;

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  PointBudget? _budget;
  List<LessonMaterial> _materials = const [];
  List<PointTransaction> _transactions = const [];
  String _materialKindFilter = 'all';
  int _section = 0; // 0 = Ученики, 1 = Уроки и ДЗ, 2 = Лента
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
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
      final results = await Future.wait([
        widget.appState.listMaterials(widget.group.id),
        widget.appState.listPointTransactions(widget.group.id),
      ]);
      if (mounted) {
        setState(() {
          _budget = budget;
          _materials = results[0] as List<LessonMaterial>;
          _transactions = results[1] as List<PointTransaction>;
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

  Future<void> _addMaterialDialog() async {
    final added = await showAddMaterialSheet(
      context,
      widget.appState,
      groupId: widget.group.id,
    );
    if (added != null) {
      await _load();
    }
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

  IconData _materialIcon(String kind) {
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

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final currentGroups = widget.appState.groups
        .where((item) => item.id == widget.group.id)
        .toList();
    final g = currentGroups.isNotEmpty ? currentGroups.first : widget.group;

    final filteredMaterials = _materialKindFilter == 'all'
        ? _materials
        : _materials.where((m) => m.kind == _materialKindFilter).toList();

    final budgetRatio = (_budget != null && _budget!.amount > 0)
        ? (_budget!.remaining / _budget!.amount).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      appBar: AppBar(title: Text(g.name)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  HeroImageBanner(
                    imageAsset:
                        LiniyaAssets.coverForCourse('${g.course} ${g.name}'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                g.course,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${g.gradeScale}-балльная шкала',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${g.branch} · ${g.scheduleLabel}, ${g.startTime}–${g.endTime}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: LiniyaColors.slate200,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: StatKpiTile(
                                icon: Icons.people_outline,
                                value: '${g.membersCount}/${g.capacity}',
                                label: 'Учеников в группе',
                              ),
                            ),
                            const SizedBox.shrink(),
                            Expanded(
                              child: StatKpiTile(
                                icon: Icons.stars_outlined,
                                value: _budget != null
                                    ? '${_budget!.remaining}'
                                    : '—',
                                label: 'Остаток баллов',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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
                        icon: const Icon(Icons.menu_book_outlined, size: 17),
                        label: Text(
                          s.tr3('Уроки и ДЗ', 'Мавод ва ДЗ', 'Materials & HW'),
                          key: const Key('group-segment-work'),
                        ),
                      ),
                      ButtonSegment<int>(
                        value: 2,
                        icon: const Icon(Icons.dynamic_feed_outlined, size: 17),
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
                                  Text(
                                    '${s.budgetLabel} (${_budget!.period == 'week' ? 'неделя' : 'месяц'})',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: cs.onSurface,
                                    ),
                                  ),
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
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      '${s.groupStudents} (${g.students.length})',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.privacyHint,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.inkSubtle,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: PaginatedSection(
                          items: g.students,
                          resetKey: g.id,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, student, _) => ListTile(
                            leading: CircleAvatar(
                              backgroundColor: context.infoBg,
                              child: Text(
                                student.name.isNotEmpty ? student.name[0] : '?',
                                style: TextStyle(
                                  color: context.infoFg,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            title: Text(
                              student.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              'Баланс: ${student.coin} б.',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.successFg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            trailing: IconButton(
                              onPressed: () => _grantPointsSheet(student),
                              tooltip: s.grantPoints,
                              icon: Icon(
                                Icons.stars_rounded,
                                color: context.accent,
                              ),
                            ),
                          ),
                        ),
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
                                style: TextStyle(color: context.inkSubtle),
                              ),
                            )
                          : Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.materialsTitle,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _addMaterialDialog,
                          icon: const Icon(Icons.add, size: 18),
                          label: Text(s.attachMaterial),
                        ),
                      ],
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final entry in const [
                            ('all', 'Все'),
                            ('pdf', 'PDF'),
                            ('text', 'Текст'),
                            ('slides', 'Слайды'),
                            ('video', 'Видео'),
                            ('plan', 'План'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  entry.$2,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: _materialKindFilter == entry.$1
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                selected: _materialKindFilter == entry.$1,
                                showCheckmark: false,
                                onSelected: (_) => setState(
                                    () => _materialKindFilter = entry.$1),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Card(
                      child: filteredMaterials.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                'Материалы выбранного типа пока не прикреплены',
                                style: TextStyle(color: context.inkSubtle),
                              ),
                            )
                          : Column(
                              children: filteredMaterials
                                  .asMap()
                                  .entries
                                  .map((e) => Column(
                                        children: [
                                          if (e.key > 0)
                                            const Divider(height: 1),
                                          ListTile(
                                            onTap: () =>
                                                showMaterialPreviewSheet(
                                              context,
                                              e.value,
                                            ),
                                            leading: Icon(
                                              _materialIcon(e.value.kind),
                                              color: cs.primary,
                                            ),
                                            title: Text(e.value.title),
                                            subtitle: Text(e.value.urlOrSize),
                                            trailing: const Icon(
                                              Icons.open_in_new,
                                              size: 16,
                                            ),
                                          ),
                                        ],
                                      ))
                                  .toList(),
                            ),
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
                              child: Text('Сданных домашних заданий пока нет.'),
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
                                        padding: const EdgeInsets.symmetric(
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
                                          style: const TextStyle(fontSize: 12),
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
                                      style: const TextStyle(fontSize: 12),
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
                          icon:
                              const Icon(Icons.add_comment_outlined, size: 18),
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
                              child:
                                  Text('Историй урока по этой группе пока нет.'),
                            ),
                          );
                        }
                        return Column(
                          children: stories
                              .map(
                                (p) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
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
