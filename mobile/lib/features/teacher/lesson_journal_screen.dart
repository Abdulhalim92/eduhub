import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/journal/lesson_window.dart';
import '../../core/journal/schedule_logic.dart' show slotEndTime;
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'behavior_tags.dart';
import 'group_points_batch_sheet.dart';
import 'journal_comment_screen.dart';
import 'journal_header.dart';
import 'journal_student_row.dart';
import 'lesson_finish_screen.dart';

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

  /// Окно редактирования: отсчитывается от начала урока («Начать урок») и длится
  /// длительность + 1 час. До начала и спустя час — только просмотр.
  LessonEditState get _editState => lessonEditState(
        openedAt: _lesson.openedAt,
        durationMin: _lesson.durationMin,
        conducted: _lesson.isConducted,
      );

  bool get _editable => _editState == LessonEditState.open;
  bool _starting = false;

  String _lockReason(AppStrings s) {
    switch (_editState) {
      case LessonEditState.notStarted:
        return s.tr3(
          'Урок ещё не начат. Нажмите «Начать урок», чтобы вести журнал.',
          'Дарс ҳанӯз оғоз нашуд. «Оғози дарс»-ро пахш кунед.',
          'Lesson not started. Tap “Start lesson” to edit the journal.',
        );
      case LessonEditState.closed:
        return s.tr3(
          'Окно отметок закрыто: прошло больше часа после урока.',
          'Тирезаи қайдҳо баста: аз дарс зиёда аз як соат гузашт.',
          'Marking window is closed: over an hour has passed since the lesson.',
        );
      case LessonEditState.conducted:
        return s.tr3(
          'Урок проведён — журнал закрыт для изменений.',
          'Дарс гузаронида шуд — журнал баста аст.',
          'Lesson conducted — journal is read-only.',
        );
      case LessonEditState.open:
        return '';
    }
  }

  void _hintLocked() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_lockReason(L10n.of(context)))),
    );
  }

  Future<void> _startLesson() async {
    if (_starting || _lesson.openedAt != null || _lesson.isConducted) return;
    final s = L10n.of(context);
    setState(() => _starting = true);
    try {
      final updated = await widget.appState.startLesson(_lesson.id);
      if (mounted) setState(() => _lesson = updated);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _updateEntry(int index, AttendanceEntry next) {
    if (!_editable) {
      _hintLocked();
      return;
    }
    setState(() {
      _entries[index] = next;
      _dirty = true;
    });
    if (!_lesson.isConducted) {
      widget.appState.saveJournalDraft(_lesson.id, _entries);
    }
  }

  void _markAllPresent() {
    if (!_editable) {
      _hintLocked();
      return;
    }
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
    if (!_editable) {
      _hintLocked();
      return;
    }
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
    if (!_editable) {
      _hintLocked();
      return;
    }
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
    if (!_editable) {
      _hintLocked();
      return false;
    }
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
    if (!_editable) {
      _hintLocked();
      return;
    }
    final s = L10n.of(context);
    final presentAndLateCount = _entries
        .where((e) =>
            e.status == AttendanceStatus.present ||
            e.status == AttendanceStatus.late)
        .length;
    final excusedCount =
        _entries.where((e) => e.status == AttendanceStatus.excused).length;

    // Сводка перед завершением: только посещаемость, без денег.
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.conductConfirmTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.conductConfirmText),
            const SizedBox(height: 8),
            Text(
              s.finishSummary(
                presentAndLateCount,
                _entries.length - presentAndLateCount,
              ),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (excusedCount > 0)
              Text(
                s.journalFinishSummaryExcused(excusedCount),
                style: TextStyle(fontSize: 13, color: ctx.inkSubtle),
              ),
            const SizedBox(height: 8),
            Text(
              s.conductConfirmHint,
              style: TextStyle(fontSize: 12.5, color: ctx.inkSubtle),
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
            child: Text(s.finishLessonAction),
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
      if (!mounted) return;
      setState(() {
        _lesson = updated;
        _dirty = false;
        _restoredDraft = false;
      });
      // Итоги урока вместо журнала: «Назад» с них возвращает на «Мой день».
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => LessonFinishScreen(
            lesson: updated,
            entries: List<AttendanceEntry>.from(_entries),
            groupName: widget.groupName,
          ),
        ),
      );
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
              foregroundColor: Colors.white,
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
    if (!_editable) {
      _hintLocked();
      return;
    }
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
    if (!_editable) {
      _hintLocked();
      return;
    }
    // Комментарий открывается в навигаторе вкладки: нижнее меню остаётся.
    final updated = await pushInTab<AttendanceEntry>(
      context,
      (_) => StudentCommentScreen(
        entry: entry,
        groupName: widget.groupName,
        gradeScale: widget.gradeScale,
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
    var pool = _entries
        .where((e) =>
            e.status != AttendanceStatus.absent &&
            e.status != AttendanceStatus.excused)
        .toList();
    // Пока посещаемость не отмечена (все absent по умолчанию) — делим весь ростер.
    if (pool.length < 2) pool = List.of(_entries);
    if (pool.length < 2) {
      _showError('Для деления на команды нужно минимум 2 ученика в группе');
      return;
    }
    final presentStudents = pool;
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
    // Пока никого не отметили присутствующим — выбираем из всего ростера.
    final effectivePool = pool.isNotEmpty ? pool : List.of(_entries);
    if (effectivePool.isEmpty) {
      _showError('В группе нет учеников для выбора');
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
        title: Row(
          children: [
            Icon(Icons.casino_outlined, color: ctx.accent),
            const SizedBox(width: 8),
            const Text('К доске / отвечает'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: ctx.infoBg,
              child: Text(
                chosen.name.isNotEmpty ? chosen.name[0] : '?',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: ctx.infoFg,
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
              style: TextStyle(fontSize: 12, color: ctx.inkSubtle),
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
                              color: ctx.accent,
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
                    style: TextStyle(color: ctx.dangerFg, fontSize: 12),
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
          ...kPositiveBehaviorTags.map(
            (t) => SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, t),
              child: Text('✅ ${L10n.of(ctx).behaviorTagLabel(t)}'),
            ),
          ),
          ...kWarningBehaviorTags.map(
            (t) => SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, t),
              child: Text('⚠️ ${L10n.of(ctx).behaviorTagLabel(t)}'),
            ),
          ),
        ],
      ),
    );
    if (chosen == null) return;
    final isNeg = isWarningBehaviorTag(chosen);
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
    if (!_editable) {
      _hintLocked();
      return;
    }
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

  Future<void> _openGroupPointsBatchSheet() async {
    if (!_editable) {
      _hintLocked();
      return;
    }
    final budget = _budget;
    if (budget == null) return;
    final s = L10n.of(context);
    final students = [
      for (final e in _entries)
        GroupStudent(id: e.studentId, name: e.name, coin: 0),
    ];
    final result = await showGroupPointsBatchSheet(
      context,
      appState: widget.appState,
      groupId: _lesson.groupId,
      students: students,
      budget: budget,
    );
    if (result != null) {
      await _loadBudget();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.queued
                  ? s.queuedPointsOffline
                  : s.batchGranted(
                      students.length,
                      budget.remaining - (result.remaining ?? budget.remaining),
                      result.remaining ?? budget.remaining,
                    ),
            ),
          ),
        );
      }
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        backgroundColor: LiniyaColors.red700,
      ),
    );
  }

  /// Группа занятия (для пометки «Замена» в шапке); null, если не найдена.
  TeacherGroup? get _group {
    for (final g in widget.appState.groups) {
      if (g.id == _lesson.groupId) return g;
    }
    return null;
  }

  String _dateLine(AppStrings s) {
    final parsed = DateTime.tryParse(_lesson.date);
    final date = parsed == null
        ? _lesson.date
        : '${parsed.day} ${s.monthShort(parsed.month)}';
    final end = slotEndTime(_lesson.startTime, _lesson.durationMin);
    return [
      '$date · ${_lesson.startTime}${end.isEmpty ? '' : '–$end'}',
      if (_group?.isSubstitution ?? false) s.substitutionLabel,
    ].join(' · ');
  }

  /// Чипы инструментов урока: таймер, случайный ученик, команды, баллы и др.
  Widget _toolChips(AppStrings s) {
    return LiniyaPillChipRow(chips: [
      LiniyaPillChip(
        icon: Icons.timer_outlined,
        label: s.toolTimer,
        onTap: _openTimerSheet,
      ),
      LiniyaPillChip(
        icon: Icons.shuffle_rounded,
        label: s.toolRandom,
        onTap: _pickRandomStudent,
      ),
      LiniyaPillChip(
        icon: Icons.groups_2_outlined,
        label: s.toolTeams,
        onTap: _openTeamMakerSheet,
      ),
      if (_budget != null)
        LiniyaPillChip(
          key: const Key('journalBatchPoints'),
          icon: Icons.stars_outlined,
          label: s.toolPoints,
          onTap: _openGroupPointsBatchSheet,
        ),
      LiniyaPillChip(
        icon: Icons.menu_book_outlined,
        label: '${s.tabMaterials} (${_lessonMaterials.length})',
        onTap: _openLessonMaterialsSheet,
      ),
      LiniyaPillChip(
        icon: Icons.auto_stories_outlined,
        label: s.classStoryTitle,
        onTap: _openPublishClassStoryDialog,
      ),
      LiniyaPillChip(
        icon: _selectionMode ? Icons.checklist_rtl : Icons.checklist,
        label: s.tr3('Массово', 'Дастаҷамъӣ', 'Bulk'),
        selected: _selectionMode,
        onTap: _toggleSelectionMode,
      ),
    ]);
  }

  /// Одна статусная полоса под шапкой: «урок не начат» / окно закрыто / проведён.
  Widget? _stateBanner(AppStrings s) {
    switch (_editState) {
      case LessonEditState.open:
        return null;
      case LessonEditState.notStarted:
        return _banner(
          const Key('journalStartHint'),
          context.infoBg,
          context.infoFg,
          Icons.info_outline,
          s.tr3(
            'Нажмите «Начать урок», чтобы открылись отметки, оценки и баллы.',
            'Барои қайди ҳозиршавӣ ва баҳо «Оғози дарс»-ро пахш кунед.',
            'Tap “Start lesson” to unlock attendance, grades, and points.',
          ),
        );
      case LessonEditState.closed:
        return _banner(const Key('journalClosedHint'), context.warningBg,
            context.warningFg, Icons.schedule_outlined, _lockReason(s));
      case LessonEditState.conducted:
        return _banner(const Key('journalConductedHint'), context.successBg,
            context.successFg, Icons.lock_outline, s.journalLockedConducted);
    }
  }

  Widget _banner(Key key, Color bg, Color fg, IconData icon, String text) {
    return Container(
      key: key,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: context.hairline)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w600, color: fg),
            ),
          ),
        ],
      ),
    );
  }

  Widget _selectionBar(AppStrings s) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: context.infoBg,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Text(
              'Выбрано: ${_selectedStudentIds.length}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: context.infoFg,
              ),
            ),
            const SizedBox(width: 8),
            ActionChip(
              label: Text(s.attPresent, style: const TextStyle(fontSize: 11)),
              onPressed: () => _applyBatchUpdate(
                (e) => e.copyWith(status: AttendanceStatus.present, lateMin: 0),
              ),
            ),
            const SizedBox(width: 6),
            ActionChip(
              label: Text(s.attAbsent, style: const TextStyle(fontSize: 11)),
              onPressed: () => _applyBatchUpdate(
                (e) => e.copyWith(status: AttendanceStatus.absent, lateMin: 0),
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
    );
  }

  Widget _restoredDraftBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.infoBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.infoFg.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.restore, size: 18, color: context.infoFg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Восстановлен локальный черновик отметок',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.infoFg,
              ),
            ),
          ),
          IconButton(
            onPressed: () {
              widget.appState.clearJournalDraft(_lesson.id);
              setState(() {
                _entries =
                    List<AttendanceEntry>.from(widget.initialDetail.students);
                _dirty = false;
                _restoredDraft = false;
              });
            },
            tooltip: 'Сбросить черновик',
            icon: Icon(Icons.close, size: 16, color: context.infoFg),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  /// Нижняя панель: пояснение про автосохранение и главное действие по
  /// состоянию урока («Начать урок» / «Закончить урок»). После проведения и
  /// по окончании окна отметок панели нет.
  Widget? _bottomBar(AppStrings s) {
    switch (_editState) {
      case LessonEditState.conducted:
      case LessonEditState.closed:
        return null;
      case LessonEditState.notStarted:
        return _barShell(
          s,
          LiniyaButton(
            key: const Key('startLesson'),
            label: s.startLessonAction,
            icon: Icons.play_arrow_rounded,
            loading: _starting,
            expanded: true,
            onPressed: _starting ? null : _startLesson,
          ),
        );
      case LessonEditState.open:
        return _barShell(
          s,
          Row(
            children: [
              if (_dirty) ...[
                Expanded(
                  child: LiniyaButton.secondary(
                    key: const Key('saveAttendance'),
                    label: s.saveAttendance,
                    loading: _saving,
                    expanded: true,
                    onPressed:
                        (_saving || _conducting) ? null : _saveAttendance,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 2,
                child: LiniyaButton(
                  key: const Key('finishLesson'),
                  label: s.finishLessonAction,
                  icon: Icons.check_rounded,
                  loading: _conducting,
                  expanded: true,
                  onPressed: (_saving || _conducting) ? null : _conductLesson,
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _barShell(AppStrings s, Widget action) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: context.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.autosaveNote,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: context.inkSubtle),
            ),
            const SizedBox(height: 8),
            action,
          ],
        ),
      ),
    );
  }

  /// Нажатие на кнопку статуса: «Опоздал» сначала спрашивает минуты.
  void _onStatusTap(int index, AttendanceEntry entry, AttendanceStatus st) {
    if (st == AttendanceStatus.late) {
      _openLateMinutesDialog(index, entry);
      return;
    }
    _updateEntry(index, entry.copyWith(status: st, lateMin: 0));
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final conducted = _lesson.isConducted;
    final q = _studentQuery.trim().toLowerCase();
    final indexedFiltered = _entries
        .asMap()
        .entries
        .where((e) => q.isEmpty || e.value.name.toLowerCase().contains(q))
        .toList();
    final banner = _stateBanner(s);
    final bar = _bottomBar(s);

    return PopScope(
      canPop: !_dirty || conducted,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _dirty && !conducted) {
          _confirmDiscardAndPop();
        }
      },
      child: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LiniyaMintHeader(
              title: widget.groupName,
              subtitle: _dateLine(s),
              onBack: () => Navigator.of(context).maybePop(),
              actions: [
                JournalTimerPill(lesson: _lesson, editState: _editState),
              ],
              extra: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  JournalCounters(
                    entries: _entries,
                    onMarkAll: _editable ? _markAllPresent : null,
                  ),
                  const SizedBox(height: 8),
                  _toolChips(s),
                ],
              ),
            ),
            if (banner != null) banner,
            if (_selectionMode) _selectionBar(s),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                children: [
                  if (_restoredDraft) _restoredDraftBanner(),
                  JournalTopicCard(lesson: _lesson, onTap: _openNotesSheet),
                  const SizedBox(height: 10),
                  if (_entries.length > 3) ...[
                    TextField(
                      onChanged: (v) => setState(() => _studentQuery = v),
                      decoration: InputDecoration(
                        hintText: s.journalSearchHint,
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_entries.isEmpty)
                    EmptyState(
                      title: s.tr3(
                          'В группе пока нет учеников',
                          'Дар гурӯҳ ҳоло хонанда нест',
                          'No students in the group yet'),
                      scene: EmptyScene.checklist,
                    )
                  else
                    PaginatedSection<MapEntry<int, AttendanceEntry>>(
                      items: indexedFiltered,
                      resetKey: q,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, item, _) {
                        final entry = item.value;
                        return JournalStudentRow(
                          entry: entry,
                          selectionMode: _selectionMode,
                          selected:
                              _selectedStudentIds.contains(entry.studentId),
                          onSelectChanged: (v) => setState(() {
                            if (v) {
                              _selectedStudentIds.add(entry.studentId);
                            } else {
                              _selectedStudentIds.remove(entry.studentId);
                            }
                          }),
                          onStatus: (st) => _onStatusTap(item.key, entry, st),
                          onComment: () => _openDetailsSheet(item.key, entry),
                          onPoints: () => _openGrantPointsSheet(entry),
                        );
                      },
                    ),
                ],
              ),
            ),
            if (bar != null) bar,
          ],
        ),
      ),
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
              style: TextStyle(fontSize: 13, color: context.dangerFg),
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
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: cs.onPrimary,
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
              style: TextStyle(
                fontSize: 12,
                color: context.successFg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_localErr != null) ...[
            const SizedBox(height: 10),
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
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                color: context.accent,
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
                    : LiniyaColors.success600,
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
    final palette = [
      (context.successBg, context.successFg),
      (context.infoBg, context.infoFg),
      (context.warningBg, context.warningFg),
      (context.dangerBg, context.dangerFg),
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
                Icon(Icons.groups_2_outlined, color: context.accent),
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


