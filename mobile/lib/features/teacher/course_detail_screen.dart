import 'package:flutter/material.dart';

import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/grading/quiz_models.dart';
import '../../data/models/course_models.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'add_material_sheet.dart';
import 'group_course_widgets.dart';
import 'item_detail_screen.dart';
import 'materials_edu_style.dart';
import 'my_courses_screen.dart';
import 'quiz_builder_screen.dart';
import 'quiz_settings_sheets.dart';

/// Подпись режима проверки теста.
String gradingModeLabel(AppStrings s, GradingMode m) => switch (m) {
      GradingMode.auto => s.gradingAuto,
      GradingMode.manual => s.gradingManual,
      GradingMode.mixed => s.gradingMixed,
    };

/// Страница курса: обложка, метаданные, привязка к группе, передача в центр,
/// структура курса (разделы -> уроки -> элементы), тесты и похожие курсы.
class CourseDetailScreen extends StatefulWidget {
  const CourseDetailScreen({
    super.key,
    required this.appState,
    required this.course,
    this.onTagTap,
    this.onAttachedGroup,
  });

  final AppState appState;
  final Course course;
  final void Function(String tag)? onTagTap;
  final void Function(int groupId)? onAttachedGroup;

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  late Course _course = widget.course;
  List<Course> _allCourses = const [];
  List<Topic> _centerTopics = const [];
  List<TeacherGroup> _allGroups = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final app = widget.appState;
    final activeCenterId = app.session?.tenantId;
    try {
      final res = await Future.wait<Object>([
        app.listMyCourses(),
        if (_course.centerId != null)
          app.listCenterCourses(_course.centerId!)
        else if (activeCenterId != null)
          app.listCenterCourses(activeCenterId),
        app.materials.topics(),
        app.teaching.groupsAcrossCenters(),
      ]);
      if (!mounted) return;
      final mine = res[0] as List<Course>;
      final hasCenterList =
          _course.centerId != null || activeCenterId != null;
      final centerCourses =
          hasCenterList ? res[1] as List<Course> : const <Course>[];
      final topicsIdx = hasCenterList ? 2 : 1;
      final groupsIdx = hasCenterList ? 3 : 2;
      final topics = res[topicsIdx] as List<Topic>;
      final centerGroupsList = res[groupsIdx] as List<dynamic>;
      final mergedGroups = <TeacherGroup>[
        for (final cg in centerGroupsList) ...(cg.groups as List<TeacherGroup>),
      ];

      final pool = <Course>[...mine, ...centerCourses];
      final updated = pool.where((c) => c.id == _course.id).firstOrNull;
      setState(() {
        if (updated != null) _course = updated;
        _allCourses = pool;
        _centerTopics = topics;
        _allGroups = mergedGroups.isNotEmpty ? mergedGroups : app.groups;
      });
    } catch (_) {
      // Игнорируем ошибку фоновой догрузки — основной курс уже передан.
    }
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _attachToGroup() async {
    final groupId = await showAttachGroupsForCourseSheet(
      context,
      widget.appState,
      course: _course,
    );
    if (groupId == null || !mounted) return;
    await _reload();
    if (!mounted) return;
    if (widget.onAttachedGroup != null) {
      Navigator.pop(context);
      widget.onAttachedGroup!(groupId);
    }
  }

  Future<void> _transfer() async {
    final s = L10n.of(context);
    final centers = widget.appState.teaching.teacherMemberships();
    if (centers.isEmpty) {
      _toast(s.transferNoCenters);
      return;
    }
    final already = _course.transfers.map((t) => t.centerId).toSet();
    final alreadyNames =
        _course.transfers.map((t) => t.centerName.toLowerCase()).toSet();
    int? pickedCenterId;
    var saving = false;

    final updated = await showModalBottomSheet<Course>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final cs = Theme.of(ctx).colorScheme;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Передать в центр',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_course.title}\nКурс появится в каталоге выбранного центра как курс этого центра.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: ctx.inkSubtle,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final m in centers) ...[
                    Builder(
                      builder: (_) {
                        final done = already.contains(m.tenantId) ||
                            alreadyNames.contains(m.tenantName.toLowerCase());
                        final sel = pickedCenterId == m.tenantId;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: done
                                ? ctx.altSurface
                                : sel
                                    ? ctx.infoBg.withValues(alpha: 0.65)
                                    : cs.surface,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: done
                                  ? null
                                  : () => setSheet(
                                      () => pickedCenterId = m.tenantId),
                              child: Opacity(
                                opacity: done ? 0.58 : 1,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: sel
                                          ? cs.primary
                                          : EduStyle.cardBorder(ctx),
                                      width: sel ? 1.4 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        sel
                                            ? Icons.radio_button_checked
                                            : Icons.radio_button_unchecked,
                                        size: 22,
                                        color: sel ? cs.primary : ctx.inkSubtle,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              m.tenantName,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              done
                                                  ? 'курс уже передан в этот центр'
                                                  : 'каталог этого центра',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: ctx.inkSubtle,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (sel)
                                        Icon(Icons.check,
                                            size: 20, color: cs.primary),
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
                  const SizedBox(height: 4),
                  Text(
                    'Передача бесплатна. Редактировать курс смогут автор и администраторы центра.',
                    style: TextStyle(fontSize: 12, color: ctx.inkSubtle),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    key: const Key('transfer-confirm-btn'),
                    onPressed: saving || pickedCenterId == null
                        ? null
                        : () async {
                            setSheet(() => saving = true);
                            try {
                              final c = await widget.appState
                                  .transferCourseToCenter(
                                      _course.id, pickedCenterId!);
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx, c);
                            } catch (e) {
                              if (!ctx.mounted) return;
                              setSheet(() => saving = false);
                              _toast(formatUserError(e, s));
                            }
                          },
                    child: const Text('Передать'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (updated != null && mounted) {
      setState(() => _course = updated);
      _toast(s.transferDone);
      await _reload();
    }
  }

  Future<void> _addSection() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _AddSectionSheet(
        appState: widget.appState,
        course: _course,
        onError: _toast,
      ),
    );
    if (added == true && mounted) {
      _toast('Раздел добавлен');
      await _reload();
    }
  }

  Future<void> _addLesson(CourseSection sec) async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _AddLessonSheet(
        appState: widget.appState,
        course: _course,
        section: sec,
        onError: _toast,
      ),
    );
    if (added == true && mounted) {
      _toast('Урок добавлен');
      await _reload();
    }
  }

  Future<void> _addLessonItem(CourseSection sec, CourseLesson lesson) async {
    final added = await showAddMaterialSheet(
      context,
      widget.appState,
      course: _course,
      sectionId: sec.id,
      lesson: lesson,
    );
    if (added == true && mounted) {
      _toast('Материал добавлен');
      await _reload();
    }
  }

  Future<void> _addTest() async {
    final created = await pushFullScreen<bool>(
      context,
      (_) => QuizBuilderScreen(appState: widget.appState, course: _course),
    );
    if (created == true && mounted) await _reload();
  }

  List<CourseTestUse> _testUses(int testId) {
    final activeGroupMap = {
      for (final g in widget.appState.groups) g.id: g,
    };
    final out = <CourseTestUse>[];
    for (final t in _centerTopics) {
      final g = activeGroupMap[t.groupId];
      if (g == null || g.courseId == null || t.sourceCourseId != g.courseId) {
        continue;
      }
      for (final it in t.items) {
        if (it.quizId == testId && !it.isQuizCopy) {
          out.add(CourseTestUse(group: g, topic: t, item: it));
        }
      }
    }
    return out;
  }

  Future<void> _openQuizGroupUse(CourseTestUse use) async {
    final changed = await showQuizGroupSettingsSheet(
      context,
      widget.appState,
      topic: use.topic,
      item: use.item,
      sourceCourse: _course,
      fromCourse: true,
      onBackToCourse: () {},
    );
    if (changed == true && mounted) await _reload();
  }

  Future<void> _openTestPage(CourseTest t) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ItemDetailScreen.courseTest(
          appState: widget.appState,
          course: _course,
          test: t,
          centerTopics: _centerTopics,
        ),
      ),
    );
    if (mounted) await _reload();
  }

  Future<void> _openLessonItem(
    int si,
    int li,
    CourseLesson lesson,
    CourseLessonItem it,
  ) async {
    if (it.isQuiz && it.quizId != null) {
      final test = _course.tests.where((t) => t.id == it.quizId).firstOrNull;
      if (test != null) {
        await _openTestPage(test);
        return;
      }
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ItemDetailScreen.courseItem(
          appState: widget.appState,
          course: _course,
          sectionIndex: si,
          lessonIndex: li,
          lesson: lesson,
          lessonItem: it,
          centerTopics: _centerTopics,
        ),
      ),
    );
    if (mounted) await _reload();
  }

  List<_SimilarCourse> _similarCourses() {
    final c = _course;
    final activeCenter = widget.appState.session?.tenantId;
    final out = <_SimilarCourse>[];
    final seen = <int>{c.id};
    for (final o in _allCourses) {
      if (!seen.add(o.id)) continue;
      if (o.archived || o.isMineInCenter) continue;
      if (!o.isPersonal && !(o.centerId == activeCenter && o.allowed)) {
        continue;
      }
      final common = o.tags.where((t) => c.tags.contains(t)).toList();
      final sameSubj = o.subject == c.subject;
      if (!sameSubj && common.isEmpty) continue;
      final why = <String>[];
      var score = 0;
      if (sameSubj) {
        why.add('тот же предмет');
        score += 3;
      }
      if (common.isNotEmpty) {
        why.add('общие теги: ${common.take(2).join(', ')}');
        score += common.length * 2;
      }
      if (o.level == c.level) {
        why.add('тот же уровень');
        score += 1;
      }
      out.add(_SimilarCourse(course: o, why: why.join(' · '), score: score));
    }
    out.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      if (cmp != 0) return cmp;
      return a.course.recentOrder.compareTo(b.course.recentOrder);
    });
    return out.take(3).toList(growable: false);
  }

  IconData _elIcon(CourseLessonItem it) => switch (it.uiType) {
        MaterialUiType.quiz => Icons.quiz_outlined,
        MaterialUiType.practice => Icons.edit_note,
        MaterialUiType.homework => Icons.assignment_outlined,
        MaterialUiType.pdf => Icons.picture_as_pdf_outlined,
        MaterialUiType.video => Icons.play_circle_outline,
        MaterialUiType.slides => Icons.slideshow_outlined,
        MaterialUiType.audio => Icons.headphones_outlined,
        MaterialUiType.note => Icons.description_outlined,
        MaterialUiType.link => Icons.link,
      };

  String _elKind(CourseLessonItem it) => switch (it.uiType) {
        MaterialUiType.quiz => 'Тест',
        MaterialUiType.practice => 'Задание · практика',
        MaterialUiType.homework => 'Задание · домашнее',
        MaterialUiType.pdf => 'Материал · PDF',
        MaterialUiType.video => 'Материал · Видео',
        MaterialUiType.slides => 'Материал · Презентация',
        MaterialUiType.audio => 'Материал · Аудио',
        MaterialUiType.note => 'Материал · Конспект',
        MaterialUiType.link => 'Материал · Ссылка',
      };

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final c = _course;
    final editable = c.isPersonal && !c.archived;
    final appGrad = EduStyle.appBarGradient(context);
    final groups = (_allGroups.isNotEmpty ? _allGroups : widget.appState.groups)
        .where((g) => g.courseId == c.id)
        .toList(growable: false);
    final tags = c.tags.isNotEmpty
        ? c.tags
        : <String>[
            if (c.subject.trim().isNotEmpty) c.subject.trim(),
            courseLevelLabel(s, c.level),
          ];
    final totalMin = EduStyle.courseTotalMinutes(c);
    final similar = _similarCourses();

    return Scaffold(
      appBar: AppBar(
        title: Text(c.title),
        backgroundColor: Colors.transparent,
        shape: const Border(),
        flexibleSpace: EduGridBackdrop(
          showBottomBorder: false,
          colors: appGrad,
          child: const SizedBox.expand(),
        ),
      ),
      body: Stack(
        children: [
          const EduItemPageBackdrop(height: 156),
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(LiniyaRadii.card),
                child: SizedBox(
                  key: const Key('courseDetailCover'),
                  height: 112,
                  child: Image.asset(
                    EduStyle.courseCoverAsset(c),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: context.infoBg,
                      alignment: Alignment.center,
                      child: Icon(Icons.menu_book_outlined,
                          size: 36, color: context.infoFg),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              DecoratedBox(
                decoration: EduStyle.cardDecoration(context),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${c.subject} · ${courseLevelLabel(s, c.level)}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: context.infoFg,
                        ),
                      ),
                      if (c.description.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          c.description,
                          style: const TextStyle(fontSize: 13.5, height: 1.4),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        'Автор: ${c.authorName}',
                        style: TextStyle(
                            fontSize: 12.5, color: context.inkSubtle),
                      ),
                      if (c.transfers.isNotEmpty ||
                          c.transferStatus != null ||
                          groups.isNotEmpty ||
                          c.archived) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final t in c.transfers)
                              EduBadge(
                                text: 'передан в центр ${t.centerName}',
                                icon: Icons.send_rounded,
                                backgroundColor: context.successBg,
                                foregroundColor: context.successFg,
                              ),
                            if (!c.isPersonal && c.transferStatus != null)
                              EduBadge(
                                text: c.isMineInCenter
                                    ? 'моя копия в центре'
                                    : 'передан преподавателем',
                                icon: Icons.person_outline,
                                backgroundColor: context.successBg,
                                foregroundColor: context.successFg,
                              ),
                            for (final g in groups)
                              EduBadge(
                                text: 'группа: ${g.name}',
                                icon: Icons.groups_outlined,
                                backgroundColor: context.infoBg,
                                foregroundColor: context.infoFg,
                              ),
                            if (c.archived)
                              EduBadge(
                                text: 'В архиве',
                                icon: Icons.archive_outlined,
                                backgroundColor: context.altSurface,
                                foregroundColor: context.inkSubtle,
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _statPill(
                            context,
                            '${c.sectionCount}',
                            EduStyle.plural(
                                c.sectionCount, 'раздел', 'раздела', 'разделов'),
                          ),
                          _statPill(
                            context,
                            '${c.lessonCount}',
                            EduStyle.plural(
                                c.lessonCount, 'урок', 'урока', 'уроков'),
                          ),
                          _statPill(
                            context,
                            '${c.itemCount}',
                            EduStyle.plural(
                                c.itemCount, 'элемент', 'элемента', 'элементов'),
                          ),
                          _statPill(context, EduStyle.durText(totalMin), ''),
                        ],
                      ),
                      if (tags.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final tag in tags)
                              InkWell(
                                borderRadius: BorderRadius.circular(7),
                                onTap: widget.onTagTap == null
                                    ? null
                                    : () {
                                        Navigator.pop(context);
                                        widget.onTagTap!(tag);
                                      },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: EduStyle.courseTagBg(context),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    tag,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: EduStyle.courseTagFg(context),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (c.canAttach) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const Key('course-attach-btn'),
                  onPressed: _attachToGroup,
                  icon: const Icon(Icons.link, size: 18),
                  label: const Text('Привязать к группе'),
                ),
              ],
              if (editable) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('course-transfer-btn'),
                  onPressed: _transfer,
                  icon: const Icon(Icons.send_outlined, size: 18),
                  label: Text(s.transferToCenter),
                ),
              ],
              if (c.isMineInCenter || !c.isPersonal) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: context.infoBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 16, color: context.infoFg),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          c.isMineInCenter
                              ? 'Это копия вашего курса в каталоге центра. Привязать к группе и редактировать её можно в «Моих курсах».'
                              : 'Курс центра: только просмотр. Свои материалы к уроку можно добавить в ленте группы.',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.infoFg,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Структура курса',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (editable)
                    TextButton.icon(
                      key: const Key('add-section-btn'),
                      onPressed: _addSection,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Добавить раздел'),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (c.sections.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    c.isPersonal
                        ? 'Разделов пока нет. Добавьте первый раздел.'
                        : 'В курсе пока нет разделов.',
                    style: TextStyle(color: context.inkSubtle, fontSize: 13),
                  ),
                )
              else
                for (var si = 0; si < c.sections.length; si++)
                  _sectionCard(context, cs, c.sections[si], si, editable),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Тесты курса',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (editable)
                    TextButton.icon(
                      key: const Key('add-course-test-btn'),
                      onPressed: _addTest,
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(s.createTest),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              if (c.tests.isEmpty)
                Text(
                  'Тестов пока нет.',
                  style: TextStyle(color: context.inkSubtle, fontSize: 13),
                )
              else
                for (final t in c.tests) _testCard(context, cs, t),
              if (similar.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Похожие курсы',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                for (final sim in similar) _similarCard(context, sim),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _statPill(BuildContext context, String bold, String label) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: context.altSurface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: bold,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: context.ink,
                ),
              ),
              if (label.isNotEmpty)
                TextSpan(
                  text: ' $label',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: context.inkSubtle,
                  ),
                ),
            ],
          ),
        ),
      );

  Widget _sectionCard(
    BuildContext context,
    ColorScheme cs,
    CourseSection sec,
    int si,
    bool editable,
  ) {
    final lCount = sec.lessons.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: EduStyle.cardDecoration(context),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LiniyaRadii.card),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: EduStyle.topicHeaderColor(context, collapsed: false),
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                child: Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: cs.primary,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${si + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.onPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        sec.title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '$lCount ${EduStyle.plural(lCount, 'урок', 'урока', 'уроков')}',
                      style: TextStyle(fontSize: 12, color: context.inkSubtle),
                    ),
                    if (editable)
                      TextButton.icon(
                        key: ValueKey('add-lesson-${sec.id}'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () => _addLesson(sec),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Урок'),
                      ),
                  ],
                ),
              ),
              if (sec.lessons.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Уроков пока нет.',
                    style: TextStyle(fontSize: 12.5, color: context.inkSubtle),
                  ),
                )
              else
                for (var li = 0; li < sec.lessons.length; li++) ...[
                  if (li > 0) Divider(height: 1, color: context.hairline),
                  _lessonBlock(context, cs, sec, sec.lessons[li], si, li, editable),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _lessonBlock(
    BuildContext context,
    ColorScheme cs,
    CourseSection sec,
    CourseLesson l,
    int si,
    int li,
    bool editable,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Урок ${li + 1}. ${l.title}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                l.dur,
                style: TextStyle(fontSize: 12, color: context.inkSubtle),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final it in l.items)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _openLessonItem(si, li, l, it),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: it.isQuiz || it.isAssignment
                            ? context.warningBg
                            : context.infoBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        _elIcon(it),
                        size: 16,
                        color: it.isQuiz || it.isAssignment
                            ? context.warningFg
                            : context.infoFg,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            it.title,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            _elKind(it),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.inkSubtle,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right,
                        size: 18, color: context.inkSubtle),
                  ],
                ),
              ),
            ),
          if (editable)
            InkWell(
              key: ValueKey('add-lesson-item-${l.id}'),
              borderRadius: BorderRadius.circular(10),
              onTap: () => _addLessonItem(sec, l),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Row(
                  children: [
                    Icon(Icons.add, size: 17, color: cs.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Добавить материал',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _testCard(BuildContext context, ColorScheme cs, CourseTest t) {
    final bank = t.effectiveBankCount;
    final n = t.effectiveQuestionCount;
    final uses = _testUses(t.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: EduStyle.cardDecoration(context),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(LiniyaRadii.card),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: BorderRadius.vertical(
                  top: const Radius.circular(LiniyaRadii.card),
                  bottom: uses.isEmpty
                      ? const Radius.circular(LiniyaRadii.card)
                      : Radius.zero,
                ),
                onTap: () => _openTestPage(t),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: context.warningBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.quiz_outlined,
                            size: 20, color: context.warningFg),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              'Банк: $bank ${EduStyle.plural(bank, 'вопрос', 'вопроса', 'вопросов')} · '
                              '${t.selectionMode == QuizSelectionMode.random ? 'случайные $n' : 'фиксированный набор'}',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.inkSubtle,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right,
                          size: 20, color: context.inkSubtle),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: context.hairline),
              if (uses.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Text(
                    'Тест пока не используется ни в одной группе',
                    style: TextStyle(fontSize: 12, color: context.inkSubtle),
                  ),
                )
              else
                for (var i = 0; i < uses.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: context.hairline),
                  ListTile(
                    dense: true,
                    title: Text(
                      '${uses[i].group.name} · ${uses[i].topic.title}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      EduStyle.quizCfgText(uses[i].item.quizConfig),
                      style: TextStyle(fontSize: 12, color: context.inkSubtle),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 18),
                    onTap: () => _openQuizGroupUse(uses[i]),
                  ),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _similarCard(BuildContext context, _SimilarCourse sim) {
    final o = sim.course;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
        decoration: EduStyle.cardDecoration(context),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(LiniyaRadii.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CourseDetailScreen(
                  appState: widget.appState,
                  course: o,
                  onTagTap: widget.onTagTap,
                  onAttachedGroup: widget.onAttachedGroup,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Image.asset(
                        EduStyle.courseCoverAsset(o),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          color: context.infoBg,
                          alignment: Alignment.center,
                          child: Icon(Icons.menu_book_outlined,
                              size: 20, color: context.infoFg),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          o.title,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          sim.why,
                          style: TextStyle(
                              fontSize: 12, color: context.inkSubtle),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, size: 18, color: context.inkSubtle),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SimilarCourse {
  const _SimilarCourse({
    required this.course,
    required this.why,
    required this.score,
  });

  final Course course;
  final String why;
  final int score;
}

class _AddSectionSheet extends StatefulWidget {
  const _AddSectionSheet({
    required this.appState,
    required this.course,
    required this.onError,
  });

  final AppState appState;
  final Course course;
  final void Function(String message) onError;

  @override
  State<_AddSectionSheet> createState() => _AddSectionSheetState();
}

class _AddSectionSheetState extends State<_AddSectionSheet> {
  final _ctrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _ctrl.text.trim();
    if (title.isEmpty) return;
    final s = L10n.of(context);
    setState(() => _saving = true);
    try {
      await widget.appState.addCourseSection(
        courseId: widget.course.id,
        title: title,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onError(formatUserError(e, s));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            18, 4, 18, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Новый раздел',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              'Курс «${widget.course.title}»',
              style: TextStyle(fontSize: 12.5, color: context.inkSubtle),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('as-title'),
              controller: _ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Название раздела',
                hintText: 'Например: Повторение',
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('as-save'),
              onPressed: _saving ? null : _save,
              child: const Text('Добавить раздел'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddLessonSheet extends StatefulWidget {
  const _AddLessonSheet({
    required this.appState,
    required this.course,
    required this.section,
    required this.onError,
  });

  final AppState appState;
  final Course course;
  final CourseSection section;
  final void Function(String message) onError;

  @override
  State<_AddLessonSheet> createState() => _AddLessonSheetState();
}

class _AddLessonSheetState extends State<_AddLessonSheet> {
  final _titleCtrl = TextEditingController();
  final _durCtrl = TextEditingController(text: '45');
  bool _saving = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _durCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final s = L10n.of(context);
    final min = int.tryParse(_durCtrl.text.trim()) ?? 45;
    final dur = '${min.clamp(1, 240)} мин';
    setState(() => _saving = true);
    try {
      await widget.appState.addCourseLesson(
        courseId: widget.course.id,
        sectionId: widget.section.id,
        title: title,
        dur: dur,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onError(formatUserError(e, s));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            18, 4, 18, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Новый урок',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              'Курс «${widget.course.title}» · раздел «${widget.section.title}»',
              style: TextStyle(fontSize: 12.5, color: context.inkSubtle),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('al-title'),
              controller: _titleCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Название урока',
                hintText: 'Например: Словари и множества',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('al-dur'),
              controller: _durCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Длительность, мин',
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('al-save'),
              onPressed: _saving ? null : _save,
              child: const Text('Добавить урок'),
            ),
          ],
        ),
      ),
    );
  }
}
