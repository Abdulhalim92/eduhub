import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/journal/group_stats.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';

/// Оценки группы (эскиз Gradebook): таблица «ученик × последние 4 занятия».
/// Цвет ячейки зависит от оценки, «б» — болел, «·» — оценки нет. Данные берутся
/// из журнала проведённых занятий; [history] можно передать готовой (карточка
/// группы уже её загрузила), иначе экран загрузит сам.
class GroupGradebookScreen extends StatefulWidget {
  const GroupGradebookScreen({
    super.key,
    required this.appState,
    required this.group,
    this.history,
  });

  final AppState appState;
  final TeacherGroup group;
  final List<LessonDetail>? history;

  @override
  State<GroupGradebookScreen> createState() => _GroupGradebookScreenState();
}

class _GroupGradebookScreenState extends State<GroupGradebookScreen> {
  List<LessonDetail>? _history;
  Object? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _history = widget.history;
    if (_history == null) _load();
  }

  Future<void> _load({bool force = false}) async {
    final ticket = ++_request;
    setState(() => _error = null);
    try {
      final h =
          await widget.appState.loadGroupHistory(widget.group.id, force: force);
      if (!mounted || ticket != _request) return;
      setState(() => _history = h);
    } catch (e) {
      if (!mounted || ticket != _request) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final now = DateTime.now();
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.gradebookTitle,
            subtitle:
                '${widget.group.name} · ${s.monthLong(now.month).toLowerCase()}',
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: _body(context, s)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AppStrings s) {
    final history = _history;
    if (history == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (history == null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            key: const Key('gradebookError'),
            card: false,
            scene: EmptyScene.wifiOff,
            title: formatUserError(_error!, s),
            actionLabel: s.retry,
            onAction: () => _load(force: true),
          ),
        ),
      );
    }
    final book = buildGradebook(history, widget.group.students);
    if (book.dates.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            key: const Key('gradebookEmpty'),
            card: false,
            scene: EmptyScene.notebook,
            title: s.gradebookEmpty,
            hint: s.gradebookEmptyHint,
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        children: [
          _DatesRow(dates: book.dates),
          const SizedBox(height: 8),
          if (book.rows.isEmpty)
            EmptyState(
              key: const Key('gradebookNoStudents'),
              card: false,
              scene: EmptyScene.book,
              title: s.groupStudents,
            )
          else
            PaginatedSection<GradebookRow>(
              items: book.rows,
              resetKey: widget.group.id,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, row, _) => _GradeRow(
                row: row,
                scale: widget.group.gradeScale,
              ),
            ),
          const SizedBox(height: 12),
          Text(
            s.gradebookLegend,
            style:
                TextStyle(fontSize: 12, height: 1.4, color: context.inkSubtle),
          ),
        ],
      ),
    );
  }
}

const double _cellSize = 44;
const double _cellGap = 6;

/// Подписи дат над столбцами ячеек: `7.12`.
class _DatesRow extends StatelessWidget {
  const _DatesRow({required this.dates});

  final List<String> dates;

  String _label(String iso) {
    final d = DateTime.tryParse(iso);
    return d == null ? iso : '${d.day}.${d.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          for (var i = 0; i < dates.length; i++) ...[
            if (i > 0) const SizedBox(width: _cellGap),
            SizedBox(
              width: _cellSize,
              child: Text(
                _label(dates[i]),
                key: Key('gradebookDate-${dates[i]}'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: context.inkSubtle,
                  fontFeatures: LiniyaType.tabular,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GradeRow extends StatelessWidget {
  const _GradeRow({required this.row, required this.scale});

  final GradebookRow row;
  final int scale;

  @override
  Widget build(BuildContext context) {
    return LiniyaCard(
      key: Key('gradebookRow-${row.studentId}'),
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              row.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: context.ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          for (var i = 0; i < row.cells.length; i++) ...[
            if (i > 0) const SizedBox(width: _cellGap),
            _GradeCellBox(cell: row.cells[i], scale: scale),
          ],
        ],
      ),
    );
  }
}

class _GradeCellBox extends StatelessWidget {
  const _GradeCellBox({required this.cell, required this.scale});

  final GradeCell cell;
  final int scale;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    Color bg = context.altSurface;
    Color fg = context.inkSubtle;
    String text = '·';
    switch (cell.kind) {
      case GradeCellKind.grade:
        final tone = gradeTone(cell.grade!, scale);
        text = '${cell.grade}';
        switch (tone) {
          case GradeTone.good:
            bg = context.successBg;
            fg = context.successFg;
          case GradeTone.fair:
            bg = context.warningBg;
            fg = context.warningFg;
          case GradeTone.poor:
            bg = context.dangerBg;
            fg = context.dangerFg;
        }
      case GradeCellKind.sick:
        text = s.gradebookSickMark;
      case GradeCellKind.empty:
        break;
    }
    return Container(
      width: _cellSize,
      height: _cellSize - 4,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: fg,
          fontFeatures: LiniyaType.tabular,
        ),
      ),
    );
  }
}
