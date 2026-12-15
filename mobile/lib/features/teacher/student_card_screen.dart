import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/journal/group_stats.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/teacher_chat_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'teacher_chat_thread_screen.dart';

/// Карточка ученика (эскиз Student): посещаемость, средняя оценка, баллы,
/// пропуски и последние занятия.
///
/// Намеренно БЕЗ телефона родителей и без долгов и оплат: преподаватель этого
/// не видит (LRN-TCH-040, BR-022). Связь с родителем — кнопка «Написать
/// родителю», она открывает чат приложения.
class StudentCardScreen extends StatefulWidget {
  const StudentCardScreen({
    super.key,
    required this.appState,
    required this.group,
    required this.student,
    this.history,
  });

  final AppState appState;
  final TeacherGroup group;
  final GroupStudent student;

  /// Проведённые занятия группы; без них экран загрузит их сам.
  final List<LessonDetail>? history;

  @override
  State<StudentCardScreen> createState() => _StudentCardScreenState();
}

class _StudentCardScreenState extends State<StudentCardScreen> {
  List<LessonDetail>? _history;
  Object? _error;
  bool _opening = false;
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

  /// Чат с родителем этого ученика: контакт ищется среди собеседников
  /// преподавателя, номер телефона нигде не запрашивается.
  Future<void> _writeParent() async {
    if (_opening) return;
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _opening = true);
    try {
      final contacts = await widget.appState.listTeacherChatContacts();
      final contact = contacts
          .where((c) =>
              c.kind == TeacherChatKind.parent &&
              c.studentId == widget.student.id)
          .firstOrNull;
      if (!mounted) return;
      if (contact == null) {
        messenger
            .showSnackBar(SnackBar(content: Text(s.parentChatUnavailable)));
        return;
      }
      await pushInTab<void>(
        context,
        (_) => TeacherChatThreadScreen(
          appState: widget.appState,
          chatId: contact.chatId,
          title: contact.title,
          subtitle: contact.subtitle,
          kind: contact.kind,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final st = widget.student;
    final history = _history;
    final stats = history == null
        ? null
        : computeStudentStats(history, studentId: st.id, name: st.name);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: st.name,
            subtitle: s.studentCardTitle,
            onBack: () => Navigator.of(context).maybePop(),
            extra: _Identity(
              name: st.name,
              group: widget.group.name,
              attendancePct: stats?.attendancePct,
            ),
          ),
          Expanded(child: _body(context, s, stats)),
          LiniyaActionBar(children: [
            LiniyaButton(
              key: const Key('studentWriteParent'),
              label: s.finishWriteParent,
              icon: Icons.chat_bubble_outline_rounded,
              expanded: true,
              loading: _opening,
              onPressed: _writeParent,
            ),
          ]),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AppStrings s, StudentStats? stats) {
    if (stats == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (stats == null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            key: const Key('studentCardError'),
            card: false,
            scene: EmptyScene.wifiOff,
            title: formatUserError(_error!, s),
            actionLabel: s.retry,
            onAction: () => _load(force: true),
          ),
        ),
      );
    }
    final avg = stats.averageGrade;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      children: [
        Row(
          children: [
            Expanded(
              child: LiniyaStatTile(
                key: const Key('studentAvg'),
                value: avg == null
                    ? s.noAttendanceData
                    : formatAverage(avg, comma: !s.isEn),
                label: s.statAverageGrade,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LiniyaStatTile(
                key: const Key('studentPoints'),
                value: '${widget.student.coin}',
                label: s.statPoints,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LiniyaStatTile(
                key: const Key('studentAbsences'),
                value: '${stats.absences}',
                label: s.statAbsences(stats.absences),
                valueColor: stats.absences > 0 ? context.dangerFg : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          s.recentLessons,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: context.ink,
          ),
        ),
        const SizedBox(height: 10),
        if (stats.recent.isEmpty)
          EmptyState(
            key: const Key('studentNoLessons'),
            scene: EmptyScene.notebook,
            title: s.noLessonsYet,
          )
        else
          for (final m in stats.recent) ...[
            _LessonMarkTile(mark: m),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 6),
        Container(
          key: const Key('studentPrivacyNote'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.blueBg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            s.studentPrivacyNote,
            style: TextStyle(fontSize: 13, height: 1.4, color: context.blueFg),
          ),
        ),
      ],
    );
  }
}

/// Аватар, имя, группа и метка посещаемости в мятной шапке.
class _Identity extends StatelessWidget {
  const _Identity({
    required this.name,
    required this.group,
    required this.attendancePct,
  });

  final String name;
  final String group;
  final int? attendancePct;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final pct = attendancePct;
    final low = pct != null && pct < 75;
    return Row(
      children: [
        LiniyaAvatar(name: name, size: 62),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: context.onHeader,
                ),
              ),
              Text(
                group,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: context.onHeaderMuted),
              ),
              const SizedBox(height: 6),
              Container(
                key: const Key('studentAttendancePill'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: low ? context.warningBg : context.successBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  pct == null ? s.attendanceUnknown : s.attendancePct(pct),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: low ? context.warningFg : context.successFg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LessonMarkTile extends StatelessWidget {
  const _LessonMarkTile({required this.mark});

  final StudentLessonMark mark;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final attended = mark.status == AttendanceStatus.present ||
        mark.status == AttendanceStatus.late;
    final d = DateTime.tryParse(mark.date);
    final title = d == null ? mark.date : '${d.day} ${s.monthShort(d.month)}';
    final status = switch (mark.status) {
      AttendanceStatus.present => s.attPresentFull,
      AttendanceStatus.late => s.attLateFull,
      AttendanceStatus.absent => s.attAbsentFull,
      AttendanceStatus.excused => s.attExcusedFull,
    };
    final parts = [
      status,
      if (mark.grade != null) s.lessonMarkGrade(mark.grade!),
      if (mark.tags.trim().isNotEmpty) mark.tags.trim(),
    ];
    return LiniyaRowCard(
      key: Key('studentLesson-${mark.date}'),
      title: title,
      subtitle: parts.join(' · '),
      minHeight: 56,
      leading: LiniyaIconBox(
        icon: attended ? Icons.check_rounded : Icons.close_rounded,
        background: attended ? context.successBg : context.dangerBg,
        foreground: attended ? context.successFg : context.dangerFg,
      ),
    );
  }
}
