import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../data/models/journal_models.dart';
import '../../data/repositories/mock_edu_repository.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Экран ведения электронного журнала конкретного занятия (LRN-TCH-020, LRN-TCH-040).
/// Важно: телефоны родителей и долги учеников не запрашиваются и не отображаются (01-roles.md).
class LessonJournalScreen extends StatefulWidget {
  const LessonJournalScreen({
    super.key,
    required this.appState,
    required this.initialDetail,
    required this.groupName,
    required this.courseName,
    required this.gradeScale,
  });

  final AppState appState;
  final LessonDetail initialDetail;
  final String groupName;
  final String courseName;
  final int gradeScale;

  @override
  State<LessonJournalScreen> createState() => _LessonJournalScreenState();
}

class _LessonJournalScreenState extends State<LessonJournalScreen> {
  late LessonDto _lesson;
  late List<AttendanceEntry> _entries;
  PointBudget? _budget;
  List<LessonMaterial> _lessonMaterials = const [];
  bool _saving = false;
  bool _conducting = false;
  bool _dirty = false;
  bool _restoredDraft = false;
  bool _selectionMode = false;
  final Set<int> _selectedStudentIds = {};
  final Set<int> _pickedRandomIds = {};
  String _studentQuery = '';

  static const _positiveTags = [
    'Активен на уроке',
    'Сдал ДЗ',
    'Помог группе',
    'Отличная работа',
  ];

  static const _warningTags = [
    'Мешал на уроке',
    'Не делал ДЗ',
    'Отвлекался (телефон)',
    'Без тетради/материалов',
    'Ушёл раньше',
  ];

  @override
  void initState() {
    super.initState();
    _lesson = widget.initialDetail.lesson;
    _entries = List<AttendanceEntry>.from(widget.initialDetail.students);
    _loadBudget();
    _loadMaterials();
    _restoreDraftIfAny();
  }

  Future<void> _restoreDraftIfAny() async {
    if (_lesson.isConducted) return;
    final draft = await widget.appState.loadJournalDraft(_lesson.id);
    if (draft == null || draft.isEmpty || !mounted) return;
    final byId = <int, Map<String, dynamic>>{};
    for (final item in draft) {
      final sid = (item['studentId'] as num?)?.toInt();
      if (sid != null) byId[sid] = item;
    }
    if (byId.isEmpty) return;

    setState(() {
      _entries = _entries.map((e) {
        final d = byId[e.studentId];
        if (d == null) return e;
        return AttendanceEntry(
          studentId: e.studentId,
          name: e.name,
          status: AttendanceStatus.fromApi(
            (d['status'] ?? e.status.apiValue).toString(),
          ),
          lateMin: (d['lateMin'] as num?)?.toInt() ?? e.lateMin,
          grade: d.containsKey('grade') ? (d['grade'] as num?)?.toInt() : e.grade,
          gradeKind: GradeKind.fromApi(
            (d['gradeKind'] ?? e.gradeKind.apiValue).toString(),
          ),
          hwStatus: HomeworkStatus.fromApi(
            (d['hwStatus'] ?? e.hwStatus.apiValue).toString(),
          ),
          tags: (d['tags'] ?? e.tags).toString(),
          comment: (d['comment'] ?? e.comment).toString(),
          reportToCenter: d['reportToCenter'] == true || e.reportToCenter,
        );
      }).toList();
      _dirty = true;
      _restoredDraft = true;
    });
  }

  Future<void> _loadBudget() async {
    try {
      final b = await widget.appState.getPointBudget(_lesson.groupId);
      if (mounted) setState(() => _budget = b);
    } catch (_) {
      // Бюджет может быть ещё не настроен администратором — не блокируем журнал.
    }
  }

  Future<void> _loadMaterials() async {
    try {
      final mats = await widget.appState.listMaterials(_lesson.groupId);
      if (mounted) setState(() => _lessonMaterials = mats);
    } catch (_) {
      // Ошибку материалов не блокируем внутри журнала.
    }
  }

  void _updateEntry(int index, AttendanceEntry next) {
    setState(() {
      _entries[index] = next;
      _dirty = true;
    });
    if (!_lesson.isConducted) {
      widget.appState.saveJournalDraft(_lesson.id, _entries);
    }
  }

  void _markAllPresent() {
    setState(() {
      _entries = _entries
          .map((e) => e.copyWith(status: AttendanceStatus.present, lateMin: 0))
          .toList();
      _dirty = true;
    });
    if (!_lesson.isConducted) {
      widget.appState.saveJournalDraft(_lesson.id, _entries);
    }
  }

  void _applyBatchUpdate(AttendanceEntry Function(AttendanceEntry e) transform) {
    if (_selectedStudentIds.isEmpty) return;
    setState(() {
      _entries = _entries.map((e) {
        if (!_selectedStudentIds.contains(e.studentId)) return e;
        return transform(e);
      }).toList();
      _dirty = true;
    });
    if (!_lesson.isConducted) {
      widget.appState.saveJournalDraft(_lesson.id, _entries);
    }
  }

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      if (!_selectionMode) {
        _selectedStudentIds.clear();
      } else {
        _selectedStudentIds.addAll(_entries.map((e) => e.studentId));
      }
    });
  }

  Future<void> _openNotesSheet() async {
    final s = L10n.of(context);
    final updated = await showModalBottomSheet<LessonDto>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LessonNotesSheet(
        appState: widget.appState,
        lesson: _lesson,
        strings: s,
      ),
    );
    if (updated != null && mounted) {
      setState(() => _lesson = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Тема и домашнее задание сохранены'),
        ),
      );
    }
  }

  Future<bool> _saveAttendance({bool silentSuccess = false}) async {
    final s = L10n.of(context);
    setState(() => _saving = true);
    try {
      final result =
          await widget.appState.saveAttendance(_lesson.id, _entries);
      final updated = result.detail;
      if (mounted) {
        setState(() {
          if (updated != null) {
            _lesson = updated.lesson;
            _entries = List<AttendanceEntry>.from(updated.students);
          }
          _dirty = false;
          _restoredDraft = false;
        });
        if (result.queued) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.queuedOffline)),
          );
        } else if (!silentSuccess) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Отметки журнала сохранены')),
          );
        }
      }
      return true;
    } catch (e) {
      if (mounted) _showError(formatUserError(e, s));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _conductLesson() async {
    final s = L10n.of(context);
    final presentAndLateCount = _entries
        .where((e) =>
            e.status == AttendanceStatus.present ||
            e.status == AttendanceStatus.late)
        .length;
    final estDirams = widget.appState.estimateLessonSalaryDirams(
      _lesson.groupId,
      presentAndLateCount,
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.conductConfirmTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.conductConfirmText),
            if (estDirams != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: LiniyaColors.emerald50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: LiniyaColors.emerald100),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.payments_outlined,
                      size: 18,
                      color: LiniyaColors.emerald700,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Предварительное начисление ($presentAndLateCount уч.): ${Dirams.format(estDirams, currencyLabel: s.somoniShort)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: LiniyaColors.emerald800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: LiniyaColors.emerald600,
            ),
            child: Text(s.conductLesson),
          ),
        ],
      ),
    );
    if (ok != true) return;

    if (_dirty) {
      final saved = await _saveAttendance(silentSuccess: true);
      if (!saved) return;
    }

    setState(() => _conducting = true);
    try {
      final updated = await widget.appState.conductLesson(_lesson.id);
      if (mounted) {
        setState(() {
          _lesson = updated;
          _dirty = false;
          _restoredDraft = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Урок переведён в «Проведён», начисление сформировано'),
          ),
        );
      }
    } catch (e) {
      if (mounted) _showError(formatUserError(e, s));
    } finally {
      if (mounted) setState(() => _conducting = false);
    }
  }

  Future<void> _confirmDiscardAndPop() async {
    final s = L10n.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.unsavedChangesTitle),
        content: Text(s.unsavedChangesBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.stay),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: LiniyaColors.red600,
            ),
            child: Text(s.discardAndExit),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => _dirty = false);
      Navigator.of(context).pop();
    }
  }

  Future<void> _openLateMinutesDialog(int index, AttendanceEntry entry) async {
    final minutes = await showDialog<int>(
      context: context,
      builder: (_) => _LateMinutesDialog(entry: entry),
    );
    if (minutes != null && minutes >= 1) {
      _updateEntry(
        index,
        entry.copyWith(
          status: AttendanceStatus.late,
          lateMin: minutes,
          reportToCenter: entry.reportToCenter || minutes >= 10,
        ),
      );
    }
  }

  Future<void> _openDetailsSheet(int index, AttendanceEntry entry) async {
    final s = L10n.of(context);
    final updated = await showModalBottomSheet<AttendanceEntry>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _StudentDetailsSheet(
        entry: entry,
        maxGrade: widget.gradeScale,
        positiveTags: _positiveTags,
        warningTags: _warningTags,
        strings: s,
      ),
    );
    if (updated != null) {
      _updateEntry(index, updated);
    }
  }

  void _openTimerSheet() {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _LessonTimerSheet(),
    );
  }

  void _openTeamMakerSheet() {
    HapticFeedback.selectionClick();
    final presentStudents = _entries
        .where((e) =>
            e.status != AttendanceStatus.absent &&
            e.status != AttendanceStatus.excused)
        .toList();
    if (presentStudents.length < 2) {
      _showError('Для деления на команды нужно минимум 2 присутствующих ученика');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _TeamMakerSheet(students: presentStudents),
    );
  }

  Future<void> _pickRandomStudent() async {
    HapticFeedback.selectionClick();
    final pool = _entries
        .where((e) =>
            e.status != AttendanceStatus.absent &&
            e.status != AttendanceStatus.excused &&
            !_pickedRandomIds.contains(e.studentId))
        .toList();
    final effectivePool = pool.isNotEmpty
        ? pool
        : _entries
            .where((e) => e.status != AttendanceStatus.absent)
            .toList();
    if (effectivePool.isEmpty) {
      _showError('Нет присутствующих учеников для выбора');
      return;
    }
    if (pool.isEmpty) {
      _pickedRandomIds.clear();
    }
    final chosen = effectivePool[math.Random().nextInt(effectivePool.length)];
    _pickedRandomIds.add(chosen.studentId);
    final chosenIdx = _entries.indexWhere((e) => e.studentId == chosen.studentId);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.casino_outlined, color: LiniyaColors.brand),
            SizedBox(width: 8),
            Text('К доске / отвечает'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: LiniyaColors.brandSubtle,
              child: Text(
                chosen.name.isNotEmpty ? chosen.name[0] : '?',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: LiniyaColors.brandDark,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              chosen.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Осталось в очереди: ${math.max(0, effectivePool.length - 1)}',
              style: const TextStyle(fontSize: 12, color: LiniyaColors.slate500),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Закрыть'),
          ),
          if (chosenIdx >= 0)
            OutlinedButton(
              onPressed: () {
                Navigator.pop(ctx);
                _openDetailsSheet(chosenIdx, chosen);
              },
              child: const Text('Оценка / Тег'),
            ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _openGrantPointsSheet(chosen);
            },
            child: const Text('Баллы'),
          ),
        ],
      ),
    );
  }

  Future<void> _openLessonMaterialsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final lessonFirst = [
              ..._lessonMaterials.where((m) => m.lessonId == _lesson.id),
              ..._lessonMaterials.where((m) => m.lessonId != _lesson.id),
            ];
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Материалы занятия',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final added = await showAddMaterialSheet(
                            ctx,
                            widget.appState,
                            groupId: _lesson.groupId,
                            lessonId: _lesson.id,
                          );
                          if (added != null) {
                            await _loadMaterials();
                            if (ctx.mounted) setSheetState(() {});
                          }
                        },
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Добавить'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (lessonFirst.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('Материалы для этого урока пока не добавлены.'),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: lessonFirst.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final m = lessonFirst[i];
                          final isThisLesson = m.lessonId == _lesson.id;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              m.kind == 'video'
                                  ? Icons.play_circle_outline
                                  : m.kind == 'text'
                                      ? Icons.article_outlined
                                      : m.kind == 'slides'
                                          ? Icons.slideshow_outlined
                                          : Icons.picture_as_pdf_outlined,
                              color: LiniyaColors.brand,
                            ),
                            title: Text(
                              m.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              '${isThisLesson ? 'К этому уроку · ' : ''}${m.urlOrSize}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(Icons.open_in_new, size: 16),
                            onTap: () => showMaterialPreviewSheet(ctx, m),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openPublishClassStoryDialog() async {
    final s = L10n.of(context);
    final titleCtrl = TextEditingController(
      text: _lesson.topic.isNotEmpty
          ? _lesson.topic
          : 'Итоги урока ${widget.groupName}',
    );
    final bodyCtrl = TextEditingController(
      text: _lesson.homework.isNotEmpty
          ? 'Сегодня на уроке разобрали новую тему. ДЗ: ${_lesson.homework}'
          : 'Провели продуктивное занятие и разобрали ключевые задачи.',
    );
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
                    style:
                        const TextStyle(color: LiniyaColors.red700, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Заголовок истории',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  minLines: 3,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Что прошли на занятии (увидят ученики и родители)',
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
                          groupId: _lesson.groupId,
                          lessonId: _lesson.id,
                          title: titleCtrl.text,
                          body: bodyCtrl.text,
                          attachmentLabel: _lessonMaterials.isNotEmpty
                              ? _lessonMaterials.first.title
                              : '',
                          materialId: _lessonMaterials.isNotEmpty
                              ? _lessonMaterials.first.id
                              : null,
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('История урока опубликована для родителей и учеников'),
        ),
      );
    }
  }

  Future<void> _openBatchTagDialog() async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Массовый тег выбранным ученикам'),
        children: [
          ..._positiveTags.map(
            (t) => SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, t),
              child: Text('✅ $t'),
            ),
          ),
          ..._warningTags.map(
            (t) => SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, t),
              child: Text('⚠️ $t'),
            ),
          ),
        ],
      ),
    );
    if (chosen == null) return;
    final isNeg = MockEduRepository.isNegativeBehaviorTag(chosen);
    _applyBatchUpdate((e) {
      final parts = e.tags
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList();
      if (!parts.contains(chosen)) parts.add(chosen);
      return e.copyWith(
        tags: parts.join(', '),
        reportToCenter: e.reportToCenter || isNeg,
      );
    });
  }

  Future<void> _openGrantPointsSheet(AttendanceEntry entry) async {
    final s = L10n.of(context);
    final result = await showModalBottomSheet<GrantPointsResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LessonGrantPointsSheet(
        appState: widget.appState,
        groupId: _lesson.groupId,
        lessonId: _lesson.id,
        entry: entry,
        budget: _budget,
        strings: s,
      ),
    );
    if (result != null) {
      await _loadBudget();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.queued
                  ? '${s.queuedPointsOffline} (${entry.name})'
                  : 'Баллы начислены (${entry.name}). Остаток бюджета: ${result.remaining}',
            ),
          ),
        );
      }
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: LiniyaColors.red700),
    );
  }

  Color _avatarBgForStatus(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return LiniyaColors.emerald100;
      case AttendanceStatus.late:
        return LiniyaColors.amber50;
      case AttendanceStatus.absent:
        return LiniyaColors.red50;
      case AttendanceStatus.excused:
        return LiniyaColors.brandSubtle;
    }
  }

  Color _avatarFgForStatus(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return LiniyaColors.emerald800;
      case AttendanceStatus.late:
        return LiniyaColors.amber700;
      case AttendanceStatus.absent:
        return LiniyaColors.red700;
      case AttendanceStatus.excused:
        return LiniyaColors.brandDark;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final conducted = _lesson.isConducted;

    final presentCount =
        _entries.where((e) => e.status == AttendanceStatus.present).length;
    final lateCount =
        _entries.where((e) => e.status == AttendanceStatus.late).length;
    final absentCount =
        _entries.where((e) => e.status == AttendanceStatus.absent).length;
    final excusedCount =
        _entries.where((e) => e.status == AttendanceStatus.excused).length;
    final graded = _entries.where((e) => e.grade != null).toList();
    final avgGrade = graded.isEmpty
        ? '—'
        : (graded.fold<int>(0, (sum, e) => sum + e.grade!) / graded.length)
            .toStringAsFixed(1);

    final q = _studentQuery.trim().toLowerCase();
    final indexedFiltered = _entries
        .asMap()
        .entries
        .where((e) => q.isEmpty || e.value.name.toLowerCase().contains(q))
        .toList();

    return PopScope(
      canPop: !_dirty || conducted,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _dirty && !conducted) {
          _confirmDiscardAndPop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.groupName,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              Text(
                '${_lesson.date} · ${_lesson.startTime} · ${widget.courseName}',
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
              onPressed: _openNotesSheet,
              tooltip: '${s.lessonTopicLabel} / ДЗ',
              icon: const Icon(Icons.edit_calendar_outlined),
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              color: cs.surface,
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: conducted
                                    ? LiniyaColors.emerald50
                                    : LiniyaColors.amber50,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                conducted ? s.statusConducted : s.statusPlanned,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: conducted
                                      ? LiniyaColors.emerald700
                                      : LiniyaColors.amber700,
                                ),
                              ),
                            ),
                            if (_budget != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: LiniyaColors.brandSubtle,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${s.budgetLabel}: ${_budget!.remaining}/${_budget!.amount}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: LiniyaColors.brandDark,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        TextButton(
                          onPressed: _markAllPresent,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('Все были'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _miniStat('Был: $presentCount', LiniyaColors.emerald50,
                          LiniyaColors.emerald800),
                      _miniStat('Опоздал: $lateCount', LiniyaColors.amber50,
                          LiniyaColors.amber700),
                      _miniStat('Не был: $absentCount', LiniyaColors.red50,
                          LiniyaColors.red700),
                      if (excusedCount > 0)
                        _miniStat('Уважит.: $excusedCount',
                            LiniyaColors.brandSubtle, LiniyaColors.brandDark),
                      _miniStat(
                        'Ср. оценка: $avgGrade',
                        isDark
                            ? LiniyaColors.darkCanvas
                            : LiniyaColors.slate100,
                        cs.onSurface,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.timer_outlined, size: 16),
                          label: const Text('Таймер', style: TextStyle(fontSize: 12)),
                          onPressed: _openTimerSheet,
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          avatar: const Icon(Icons.casino_outlined, size: 16),
                          label: const Text('Рандом', style: TextStyle(fontSize: 12)),
                          onPressed: _pickRandomStudent,
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          avatar: const Icon(Icons.groups_2_outlined, size: 16),
                          label: const Text('Команды', style: TextStyle(fontSize: 12)),
                          onPressed: _openTeamMakerSheet,
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          avatar: const Icon(Icons.menu_book_outlined, size: 16),
                          label: Text(
                            'Материалы (${_lessonMaterials.length})',
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: _openLessonMaterialsSheet,
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          avatar: const Icon(Icons.auto_stories_outlined, size: 16),
                          label: Text(
                            s.classStoryTitle,
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: _openPublishClassStoryDialog,
                        ),
                        const SizedBox(width: 6),
                        FilterChip(
                          avatar: Icon(
                            _selectionMode
                                ? Icons.checklist_rtl
                                : Icons.checklist,
                            size: 16,
                          ),
                          label: const Text('Массово',
                              style: TextStyle(fontSize: 12)),
                          selected: _selectionMode,
                          onSelected: (_) => _toggleSelectionMode(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_selectionMode)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                color: LiniyaColors.brandSubtle,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Text(
                        'Выбрано: ${_selectedStudentIds.length}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: LiniyaColors.brandDark,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        label: const Text('Был', style: TextStyle(fontSize: 11)),
                        onPressed: () => _applyBatchUpdate(
                          (e) => e.copyWith(
                            status: AttendanceStatus.present,
                            lateMin: 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ActionChip(
                        label: const Text('Не был', style: TextStyle(fontSize: 11)),
                        onPressed: () => _applyBatchUpdate(
                          (e) => e.copyWith(
                            status: AttendanceStatus.absent,
                            lateMin: 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ActionChip(
                        label: const Text('ДЗ ✓', style: TextStyle(fontSize: 11)),
                        onPressed: () => _applyBatchUpdate(
                          (e) => e.copyWith(hwStatus: HomeworkStatus.done),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ActionChip(
                        label: const Text('Тег +', style: TextStyle(fontSize: 11)),
                        onPressed: _openBatchTagDialog,
                      ),
                    ],
                  ),
                ),
              ),
            Divider(
              height: 1,
              color: isDark ? LiniyaColors.darkBorder : LiniyaColors.slate200,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  if (_restoredDraft) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: LiniyaColors.brandSubtle,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: LiniyaColors.brandLight),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.restore,
                            size: 18,
                            color: LiniyaColors.brandDark,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Восстановлен локальный черновик отметок',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: LiniyaColors.brandDark,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              widget.appState.clearJournalDraft(_lesson.id);
                              setState(() {
                                _entries = List<AttendanceEntry>.from(
                                    widget.initialDetail.students);
                                _dirty = false;
                                _restoredDraft = false;
                              });
                            },
                            tooltip: 'Сбросить черновик',
                            icon: const Icon(
                              Icons.close,
                              size: 16,
                              color: LiniyaColors.brandDark,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                  ],
                  _buildTopicCard(s),
                  const SizedBox(height: 10),
                  if (_entries.length > 3) ...[
                    TextField(
                      onChanged: (v) => setState(() => _studentQuery = v),
                      decoration: InputDecoration(
                        hintText: s.tr(
                          'Поиск ученика по имени...',
                          'Ҷустуҷӯи донишҷӯ бо ном...',
                        ),
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  ...indexedFiltered.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _buildStudentCard(s, item.key, item.value),
                    ),
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surface,
                  border: Border(
                    top: BorderSide(
                      color: isDark
                          ? LiniyaColors.darkBorder
                          : LiniyaColors.slate200,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed:
                            (_saving || _conducting) ? null : _saveAttendance,
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(s.saveAttendance),
                      ),
                    ),
                    if (!conducted) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed:
                              (_saving || _conducting) ? null : _conductLesson,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: LiniyaColors.emerald600,
                          ),
                          child: _conducting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(s.conductLesson),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniStat(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildTopicCard(AppStrings s) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasTopic = _lesson.topic.trim().isNotEmpty;
    final hasHw = _lesson.homework.trim().isNotEmpty;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _openNotesSheet,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: LiniyaColors.brandSubtle,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.menu_book_outlined,
                  color: LiniyaColors.brandDark,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasTopic ? _lesson.topic : 'Укажите тему занятия и ДЗ',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: hasTopic
                            ? cs.onSurface
                            : (isDark
                                ? LiniyaColors.darkSubtext
                                : LiniyaColors.slate500),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasHw
                          ? '${s.lessonHomeworkLabel}: ${_lesson.homework}'
                          : 'Нажмите, чтобы добавить домашнее задание',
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
              Icon(
                Icons.edit_outlined,
                size: 18,
                color: cs.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _gradeKindLabel(GradeKind kind) {
    switch (kind) {
      case GradeKind.lesson:
        return 'Урок';
      case GradeKind.homework:
        return 'ДЗ';
      case GradeKind.exam:
        return 'Контр.';
    }
  }

  Widget _buildStudentCard(
      AppStrings s, int index, AttendanceEntry entry) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final quickGrades =
        widget.gradeScale == 5 ? const [5, 4, 3, 2] : const [100, 90, 80, 70];
    final tagParts = entry.tags
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final isSelected = _selectedStudentIds.contains(entry.studentId);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (_selectionMode)
                  Checkbox(
                    value: isSelected,
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedStudentIds.add(entry.studentId);
                        } else {
                          _selectedStudentIds.remove(entry.studentId);
                        }
                      });
                    },
                  ),
                CircleAvatar(
                  radius: 17,
                  backgroundColor: _avatarBgForStatus(entry.status),
                  child: Text(
                    entry.name.isNotEmpty ? entry.name[0].toUpperCase() : '?',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _avatarFgForStatus(entry.status),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    entry.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                if (entry.reportToCenter)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Tooltip(
                      message: 'Сигнал передаётся центру и родителям',
                      child: Icon(
                        Icons.campaign_outlined,
                        size: 18,
                        color: LiniyaColors.red600,
                      ),
                    ),
                  ),
                if (entry.grade != null)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: LiniyaColors.brandSubtle,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${_gradeKindLabel(entry.gradeKind)}: ${entry.grade}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: LiniyaColors.brandDark,
                      ),
                    ),
                  ),
                IconButton(
                  onPressed: () => _openDetailsSheet(index, entry),
                  icon: const Icon(Icons.edit_note_outlined),
                  tooltip: '${s.gradeLabel} / ${s.commentTagLabel}',
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  onPressed: () => _openGrantPointsSheet(entry),
                  icon: const Icon(
                    Icons.stars_rounded,
                    color: LiniyaColors.emerald600,
                  ),
                  tooltip: s.grantPoints,
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            if (tagParts.isNotEmpty || entry.hwStatus != HomeworkStatus.none)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 2),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (entry.hwStatus != HomeworkStatus.none)
                      _miniStat(
                        switch (entry.hwStatus) {
                          HomeworkStatus.done => 'ДЗ: Сдано',
                          HomeworkStatus.partial => 'ДЗ: Частично',
                          HomeworkStatus.notDone => 'ДЗ: Не сделано',
                          HomeworkStatus.none => '',
                        },
                        entry.hwStatus == HomeworkStatus.done
                            ? LiniyaColors.emerald50
                            : entry.hwStatus == HomeworkStatus.partial
                                ? LiniyaColors.amber50
                                : LiniyaColors.red50,
                        entry.hwStatus == HomeworkStatus.done
                            ? LiniyaColors.emerald800
                            : entry.hwStatus == HomeworkStatus.partial
                                ? LiniyaColors.amber700
                                : LiniyaColors.red700,
                      ),
                    ...tagParts.map((t) {
                      final isNeg = MockEduRepository.isNegativeBehaviorTag(t);
                      return _miniStat(
                        t,
                        isNeg ? LiniyaColors.red50 : LiniyaColors.emerald50,
                        isNeg
                            ? LiniyaColors.red700
                            : LiniyaColors.emerald800,
                      );
                    }),
                  ],
                ),
              ),
            if (entry.comment.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  entry.comment,
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: isDark
                        ? LiniyaColors.darkSubtext
                        : LiniyaColors.slate500,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _statusChip(
                  label: s.attPresent,
                  selected: entry.status == AttendanceStatus.present,
                  selectedColor: LiniyaColors.emerald100,
                  selectedTextColor: LiniyaColors.emerald800,
                  onTap: () => _updateEntry(
                    index,
                    entry.copyWith(
                      status: AttendanceStatus.present,
                      lateMin: 0,
                    ),
                  ),
                ),
                _statusChip(
                  label: entry.status == AttendanceStatus.late &&
                          entry.lateMin > 0
                      ? '${s.attLate} (${entry.lateMin}м)'
                      : s.attLate,
                  selected: entry.status == AttendanceStatus.late,
                  selectedColor: LiniyaColors.amber50,
                  selectedTextColor: LiniyaColors.amber700,
                  onTap: () => _openLateMinutesDialog(index, entry),
                ),
                _statusChip(
                  label: s.attAbsent,
                  selected: entry.status == AttendanceStatus.absent,
                  selectedColor: LiniyaColors.red50,
                  selectedTextColor: LiniyaColors.red700,
                  onTap: () => _updateEntry(
                    index,
                    entry.copyWith(
                      status: AttendanceStatus.absent,
                      lateMin: 0,
                    ),
                  ),
                ),
                _statusChip(
                  label: s.attExcused,
                  selected: entry.status == AttendanceStatus.excused,
                  selectedColor: LiniyaColors.brandSubtle,
                  selectedTextColor: LiniyaColors.brandDark,
                  onTap: () => _updateEntry(
                    index,
                    entry.copyWith(
                      status: AttendanceStatus.excused,
                      lateMin: 0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${s.gradeLabel}:',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark
                        ? LiniyaColors.darkSubtext
                        : LiniyaColors.slate500,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: quickGrades.map((gVal) {
                        final isSel = entry.grade == gVal;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _updateEntry(
                              index,
                              entry.copyWith(
                                grade: isSel ? null : gVal,
                                clearGrade: isSel,
                              ),
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: isSel
                                    ? LiniyaColors.brand
                                    : (isDark
                                        ? LiniyaColors.darkCanvas
                                        : LiniyaColors.slate50),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSel
                                      ? LiniyaColors.brand
                                      : (isDark
                                          ? LiniyaColors.darkBorder
                                          : LiniyaColors.slate200),
                                ),
                              ),
                              child: Text(
                                '$gVal',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isSel
                                      ? Colors.white
                                      : (isDark
                                          ? LiniyaColors.darkText
                                          : LiniyaColors.slate700),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip({
    required String label,
    required bool selected,
    required Color selectedColor,
    required Color selectedTextColor,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected
              ? selectedTextColor
              : (isDark ? LiniyaColors.darkText : LiniyaColors.slate700),
        ),
      ),
      selected: selected,
      selectedColor: selectedColor,
      backgroundColor: isDark ? LiniyaColors.darkCanvas : LiniyaColors.slate50,
      showCheckmark: false,
      side: BorderSide(
        color: selected
            ? selectedTextColor.withAlpha(102)
            : (isDark ? LiniyaColors.darkBorder : LiniyaColors.slate200),
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _LessonNotesSheet extends StatefulWidget {
  const _LessonNotesSheet({
    required this.appState,
    required this.lesson,
    required this.strings,
  });

  final AppState appState;
  final LessonDto lesson;
  final AppStrings strings;

  @override
  State<_LessonNotesSheet> createState() => _LessonNotesSheetState();
}

class _LessonNotesSheetState extends State<_LessonNotesSheet> {
  late final TextEditingController _topicCtrl;
  late final TextEditingController _hwCtrl;
  bool _saving = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _topicCtrl = TextEditingController(text: widget.lesson.topic);
    _hwCtrl = TextEditingController(text: widget.lesson.homework);
  }

  @override
  void dispose() {
    _topicCtrl.dispose();
    _hwCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        18,
        16,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${s.lessonTopicLabel} & ДЗ',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          if (_err != null) ...[
            const SizedBox(height: 8),
            Text(
              _err!,
              style: const TextStyle(fontSize: 13, color: LiniyaColors.red700),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _topicCtrl,
            decoration: InputDecoration(
              labelText: s.lessonTopicLabel,
              hintText: 'Например: Списки, кортежи и срезы в Python',
              prefixIcon: const Icon(Icons.menu_book_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _hwCtrl,
            maxLines: 3,
            minLines: 2,
            decoration: InputDecoration(
              labelText: s.lessonHomeworkLabel,
              hintText: 'Задачи, тест или параграф на дом',
              prefixIcon: const Icon(Icons.assignment_outlined),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _saving
                ? null
                : () async {
                    setState(() {
                      _saving = true;
                      _err = null;
                    });
                    try {
                      final updated = await widget.appState.updateLessonNotes(
                        lessonId: widget.lesson.id,
                        topic: _topicCtrl.text,
                        homework: _hwCtrl.text,
                      );
                      if (context.mounted) Navigator.pop(context, updated);
                    } catch (e) {
                      if (mounted) {
                        setState(() {
                          _saving = false;
                          _err = formatUserError(e, s);
                        });
                      }
                    }
                  },
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(s.save),
          ),
        ],
      ),
    );
  }
}

class _LateMinutesDialog extends StatefulWidget {
  const _LateMinutesDialog({required this.entry});

  final AttendanceEntry entry;

  @override
  State<_LateMinutesDialog> createState() => _LateMinutesDialogState();
}

class _LateMinutesDialogState extends State<_LateMinutesDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: widget.entry.lateMin > 0 ? '${widget.entry.lateMin}' : '10',
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Опоздание: ${widget.entry.name}'),
      content: TextField(
        controller: _ctrl,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Минуты опоздания',
          suffixText: 'мин',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        ElevatedButton(
          onPressed: () {
            final val = int.tryParse(_ctrl.text.trim()) ?? 0;
            if (val < 1) return;
            Navigator.pop(context, val);
          },
          child: const Text('Применить'),
        ),
      ],
    );
  }
}

class _StudentDetailsSheet extends StatefulWidget {
  const _StudentDetailsSheet({
    required this.entry,
    required this.maxGrade,
    required this.positiveTags,
    required this.warningTags,
    required this.strings,
  });

  final AttendanceEntry entry;
  final int maxGrade;
  final List<String> positiveTags;
  final List<String> warningTags;
  final AppStrings strings;

  @override
  State<_StudentDetailsSheet> createState() => _StudentDetailsSheetState();
}

class _StudentDetailsSheetState extends State<_StudentDetailsSheet> {
  late final TextEditingController _gradeCtrl;
  late final TextEditingController _tagsCtrl;
  late final TextEditingController _commentCtrl;
  late GradeKind _gradeKind;
  late HomeworkStatus _hwStatus;
  late bool _reportToCenter;
  String? _err;

  @override
  void initState() {
    super.initState();
    _gradeCtrl = TextEditingController(
      text: widget.entry.grade != null ? '${widget.entry.grade}' : '',
    );
    _tagsCtrl = TextEditingController(text: widget.entry.tags);
    _commentCtrl = TextEditingController(text: widget.entry.comment);
    _gradeKind = widget.entry.gradeKind;
    _hwStatus = widget.entry.hwStatus;
    _reportToCenter = widget.entry.reportToCenter;
  }

  @override
  void dispose() {
    _gradeCtrl.dispose();
    _tagsCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  List<String> _parseTags(String raw) => raw
      .split(',')
      .map((t) => t.trim())
      .where((t) => t.isNotEmpty)
      .toList();

  void _toggleTag(String tag, {bool isWarning = false}) {
    final current = _parseTags(_tagsCtrl.text);
    final adding = !current.contains(tag);
    if (adding) {
      current.add(tag);
    } else {
      current.remove(tag);
    }
    setState(() {
      _tagsCtrl.text = current.join(', ');
      if (adding && isWarning) {
        _reportToCenter = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final maxGrade = widget.maxGrade;
    final selectedTags = _parseTags(_tagsCtrl.text);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.entry.name,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            if (_err != null) ...[
              const SizedBox(height: 8),
              Text(
                _err!,
                style: const TextStyle(fontSize: 13, color: LiniyaColors.red700),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _gradeCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: '${s.gradeLabel} (0..$maxGrade)',
                hintText: maxGrade == 5 ? 'Например: 5' : 'Например: 92',
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Тип оценки',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? LiniyaColors.darkSubtext : LiniyaColors.slate700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                for (final item in const [
                  (GradeKind.lesson, 'Урок'),
                  (GradeKind.homework, 'ДЗ'),
                  (GradeKind.exam, 'Контр./Экзамен'),
                ])
                  ChoiceChip(
                    label: Text(item.$2, style: const TextStyle(fontSize: 12)),
                    selected: _gradeKind == item.$1,
                    onSelected: (_) => setState(() => _gradeKind = item.$1),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Проверка ДЗ',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? LiniyaColors.darkSubtext : LiniyaColors.slate700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final item in const [
                  (HomeworkStatus.none, 'Не задавалось'),
                  (HomeworkStatus.done, 'Сдано ✓'),
                  (HomeworkStatus.partial, 'Частично ½'),
                  (HomeworkStatus.notDone, 'Не сделано ✗'),
                ])
                  ChoiceChip(
                    label: Text(item.$2, style: const TextStyle(fontSize: 12)),
                    selected: _hwStatus == item.$1,
                    selectedColor: item.$1 == HomeworkStatus.done
                        ? LiniyaColors.emerald100
                        : item.$1 == HomeworkStatus.partial
                            ? LiniyaColors.amber50
                            : item.$1 == HomeworkStatus.notDone
                                ? LiniyaColors.red50
                                : null,
                    onSelected: (_) => setState(() {
                      _hwStatus = item.$1;
                      if (item.$1 == HomeworkStatus.notDone) {
                        _reportToCenter = true;
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Позитивные отметки (ClassDojo)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: LiniyaColors.emerald700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: widget.positiveTags
                  .map(
                    (tag) => FilterChip(
                      label: Text(tag, style: const TextStyle(fontSize: 12)),
                      selected: selectedTags.contains(tag),
                      selectedColor: LiniyaColors.emerald100,
                      onSelected: (_) => _toggleTag(tag),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 10),
            const Text(
              'Замечания (уведомит центр и родителя)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: LiniyaColors.red700,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: widget.warningTags
                  .map(
                    (tag) => FilterChip(
                      label: Text(tag, style: const TextStyle(fontSize: 12)),
                      selected: selectedTags.contains(tag),
                      selectedColor: LiniyaColors.red50,
                      onSelected: (_) => _toggleTag(tag, isWarning: true),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _tagsCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: s.commentTagLabel,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _commentCtrl,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Комментарий родителю / заметка',
                hintText: 'Например: отлично решил задачи у доски, но отвлекался в начале',
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Сообщить администрации центра',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Создаст сигнал в кабинете директора и оповестит родителей',
                style: TextStyle(fontSize: 11),
              ),
              value: _reportToCenter,
              onChanged: (v) => setState(() => _reportToCenter = v),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () {
                final rawGrade = _gradeCtrl.text.trim();
                int? parsedGrade;
                if (rawGrade.isNotEmpty) {
                  parsedGrade = int.tryParse(rawGrade);
                  if (parsedGrade == null ||
                      parsedGrade < 0 ||
                      parsedGrade > maxGrade) {
                    setState(() => _err = 'Оценка должна быть от 0 до $maxGrade');
                    return;
                  }
                }
                Navigator.pop(
                  context,
                  widget.entry.copyWith(
                    grade: parsedGrade,
                    clearGrade: rawGrade.isEmpty,
                    gradeKind: _gradeKind,
                    hwStatus: _hwStatus,
                    tags: _tagsCtrl.text.trim(),
                    comment: _commentCtrl.text.trim(),
                    reportToCenter: _reportToCenter,
                  ),
                );
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}

class _LessonGrantPointsSheet extends StatefulWidget {
  const _LessonGrantPointsSheet({
    required this.appState,
    required this.groupId,
    required this.lessonId,
    required this.entry,
    required this.budget,
    required this.strings,
  });

  final AppState appState;
  final int groupId;
  final int lessonId;
  final AttendanceEntry entry;
  final PointBudget? budget;
  final AppStrings strings;

  @override
  State<_LessonGrantPointsSheet> createState() =>
      _LessonGrantPointsSheetState();
}

class _LessonGrantPointsSheetState extends State<_LessonGrantPointsSheet> {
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
            '${s.grantPointsTitle}: ${widget.entry.name}',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          if (widget.budget != null) ...[
            const SizedBox(height: 4),
            Text(
              'Остаток бюджета группы: ${widget.budget!.remaining} из ${widget.budget!.amount}',
              style: const TextStyle(
                fontSize: 12,
                color: LiniyaColors.emerald700,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_localErr != null) ...[
            const SizedBox(height: 10),
            Text(
              _localErr!,
              style: const TextStyle(
                fontSize: 13,
                color: LiniyaColors.red700,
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
              hintText: 'Активность и решение задач на уроке',
            ),
          ),
          const SizedBox(height: 16),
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
                        () => _localErr = 'Укажите причину (минимум 5 символов)',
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
                        studentId: widget.entry.studentId,
                        amount: amount,
                        reason: reason,
                        lessonId: widget.lessonId,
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
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(s.grantPoints),
          ),
        ],
      ),
    );
  }
}

class _LessonTimerSheet extends StatefulWidget {
  const _LessonTimerSheet();

  @override
  State<_LessonTimerSheet> createState() => _LessonTimerSheetState();
}

class _LessonTimerSheetState extends State<_LessonTimerSheet> {
  Timer? _timer;
  int _totalSeconds = 300;
  int _remainingSeconds = 300;
  bool _running = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _setPreset(int minutes) {
    _timer?.cancel();
    setState(() {
      _running = false;
      _totalSeconds = minutes * 60;
      _remainingSeconds = minutes * 60;
    });
  }

  void _toggleRun() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    if (_remainingSeconds <= 0) {
      _remainingSeconds = _totalSeconds;
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        if (_remainingSeconds > 0) {
          _remainingSeconds--;
        } else {
          _running = false;
          t.cancel();
        }
      });
    });
  }

  String _fmt(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final progress =
        _totalSeconds > 0 ? (_remainingSeconds / _totalSeconds).clamp(0.0, 1.0) : 0.0;
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Таймер задания на уроке',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [3, 5, 10, 15]
                  .map(
                    (m) => ChoiceChip(
                      label: Text('$m мин'),
                      selected: _totalSeconds == m * 60,
                      onSelected: (_) => _setPreset(m),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 14),
            Text(
              _fmt(_remainingSeconds),
              style: const TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                color: LiniyaColors.brandDark,
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                color: _remainingSeconds <= 30
                    ? LiniyaColors.red600
                    : LiniyaColors.emerald600,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _setPreset(_totalSeconds ~/ 60),
                    icon: const Icon(Icons.replay),
                    label: const Text('Сброс'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _toggleRun,
                    icon: Icon(_running ? Icons.pause : Icons.play_arrow),
                    label: Text(_running ? 'Пауза' : 'Старт'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(L10n.of(context).close),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamMakerSheet extends StatefulWidget {
  const _TeamMakerSheet({required this.students});

  final List<AttendanceEntry> students;

  @override
  State<_TeamMakerSheet> createState() => _TeamMakerSheetState();
}

class _TeamMakerSheetState extends State<_TeamMakerSheet> {
  int _teamCount = 2;
  late List<AttendanceEntry> _shuffled;

  @override
  void initState() {
    super.initState();
    _shuffled = List<AttendanceEntry>.from(widget.students)..shuffle();
  }

  void _reshuffle() {
    HapticFeedback.selectionClick();
    setState(() {
      _shuffled = List<AttendanceEntry>.from(widget.students)..shuffle();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final maxTeams = math.min(4, widget.students.length);
    final effectiveTeams = _teamCount.clamp(2, maxTeams);
    final teams = List.generate(effectiveTeams, (_) => <AttendanceEntry>[]);
    for (var i = 0; i < _shuffled.length; i++) {
      teams[i % effectiveTeams].add(_shuffled[i]);
    }
    const palette = [
      (LiniyaColors.emerald50, LiniyaColors.emerald800),
      (LiniyaColors.brandSubtle, LiniyaColors.brandDark),
      (LiniyaColors.amber50, LiniyaColors.amber700),
      (LiniyaColors.red50, LiniyaColors.red700),
    ];

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.groups_2_outlined, color: LiniyaColors.brand),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.tr3(
                      'Деление на команды',
                      'Тақсим ба гурӯҳҳо',
                      'Random Team Maker',
                    ),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: s.tr3('Перемешать', 'Омезиш', 'Shuffle'),
                  onPressed: _reshuffle,
                  icon: const Icon(Icons.shuffle),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (var n = 2; n <= maxTeams; n++)
                  ChoiceChip(
                    label: Text('$n ${s.tr3('команды', 'гурӯҳ', 'teams')}'),
                    selected: effectiveTeams == n,
                    onSelected: (_) => setState(() => _teamCount = n),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ...teams.asMap().entries.map((entry) {
              final idx = entry.key;
              final members = entry.value;
              final colors = palette[idx % palette.length];
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.$1,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s.tr3('Команда', 'Даста', 'Team')} ${idx + 1} (${members.length})',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: colors.$2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: members
                          .map(
                            (m) => Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                m.name,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 6),
            ElevatedButton.icon(
              onPressed: _reshuffle,
              icon: const Icon(Icons.shuffle, size: 18),
              label: Text(
                s.tr3('Перемешать заново', 'Аз нав омезиш', 'Shuffle again'),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.close),
            ),
          ],
        ),
      ),
    );
  }
}


