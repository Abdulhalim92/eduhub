import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'materials_edu_style.dart';

/// Прикрепление курса к группе и открепление (LRN-TCH-030, BR-042).
/// Возвращает true, если курс группы изменился.
Future<bool> changeGroupCourse(
  BuildContext context,
  AppState app, {
  required TeacherGroup group,
  required Course? course, // null — открепить
  int? targetCenterId,
}) async {
  final s = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  if (course == null) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.detachCourseTitle),
        content: Text(s.detachCourseBody(group.course, group.name)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
          TextButton(
              key: const Key('confirmDetach'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.detachCourseAction)),
        ],
      ),
    );
    if (ok != true) return false;
  } else if (group.hasCourse && group.courseId != course.id) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.replaceCourseAction),
        content: Text(s.replaceCourseBody(group.course, course.title)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
          TextButton(
              key: const Key('confirmReplace'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.replaceCourseAction)),
        ],
      ),
    );
    if (ok != true) return false;
  }
  try {
    if (targetCenterId != null && app.session?.tenantId != targetCenterId) {
      await app.switchTeacherCenter(targetCenterId);
    }
    await app.setGroupCourse(groupId: group.id, courseId: course?.id);
    messenger.showSnackBar(SnackBar(
      content: Text(course == null
          ? s.courseDetachedMsg(group.name)
          : s.courseAttachedMsg(course.title, group.name)),
    ));
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    return false;
  }
}

/// Шторка «Привязать курс / Заменить курс» для выбранной группы по прототипу.
/// Показывает два раздела: «Мои курсы» и «Курсы центра, разрешённые вам».
Future<bool?> showAttachCourseSheet(
  BuildContext context,
  AppState app, {
  required TeacherGroup group,
}) async {
  final s = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final centerId = app.session?.tenantId;
  final centerName = app.session?.tenantName ?? '';
  List<Course> own = const [];
  List<Course> catalog = const [];
  try {
    final res = await Future.wait<List<Course>>([
      app.listMyCourses(),
      if (centerId != null) app.listCenterCourses(centerId),
    ]);
    own = res[0].where((c) => !c.archived).toList(growable: false);
    catalog = (res.length > 1 ? res[1] : const <Course>[])
        .where((c) => c.canAttach)
        .toList(growable: false);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    return null;
  }
  if (!context.mounted) return null;

  int? selectedId = group.courseId;
  var saving = false;

  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final cs = Theme.of(ctx).colorScheme;
        final allCourses = [...own, ...catalog];
        final picked = allCourses.where((c) => c.id == selectedId).firstOrNull;

        Widget courseOption(Course c) {
          final sel = c.id == selectedId;
          final cur = group.courseId == c.id;
          final n = c.lessonCount;
          final sub =
              '${c.subject} · $n ${EduStyle.plural(n, 'урок', 'урока', 'уроков')}${cur ? ' · привязан сейчас' : ''}';
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: sel ? ctx.infoBg.withValues(alpha: 0.65) : cs.surface,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: ValueKey('pick-course-${c.id}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => setSheet(() => selectedId = c.id),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: sel ? cs.primary : EduStyle.cardBorder(ctx),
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
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.title,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              sub,
                              style: TextStyle(
                                fontSize: 12,
                                color: ctx.inkSubtle,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (sel) Icon(Icons.check, size: 20, color: cs.primary),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    group.hasCourse ? 'Заменить курс' : 'Привязать курс',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    centerName.isEmpty
                        ? group.name
                        : '${group.name} · $centerName',
                    style: TextStyle(fontSize: 12.5, color: ctx.inkSubtle),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Мои курсы',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: ctx.inkSubtle,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (own.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Своих курсов пока нет.',
                        style: TextStyle(fontSize: 12.5, color: ctx.inkSubtle),
                      ),
                    )
                  else
                    for (final c in own) courseOption(c),
                  const SizedBox(height: 8),
                  Text(
                    'Курсы центра, разрешённые вам',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: ctx.inkSubtle,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (catalog.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Центр пока не открыл вам ни одного курса.',
                        key: const Key('noCenterCourses'),
                        style: TextStyle(fontSize: 12.5, color: ctx.inkSubtle),
                      ),
                    )
                  else
                    for (final c in catalog) courseOption(c),
                  const SizedBox(height: 10),
                  FilledButton(
                    key: const Key('attach-confirm-btn'),
                    onPressed: saving || picked == null
                        ? null
                        : () async {
                            if (picked.id == group.courseId) {
                              Navigator.pop(ctx, false);
                              return;
                            }
                            setSheet(() => saving = true);
                            try {
                              await app.setGroupCourse(
                                groupId: group.id,
                                courseId: picked.id,
                              );
                              if (!ctx.mounted) return;
                              messenger.showSnackBar(SnackBar(
                                content: Text(
                                    'Курс «${picked.title}» привязан к группе «${group.name}»'),
                              ));
                              Navigator.pop(ctx, true);
                            } catch (e) {
                              if (!ctx.mounted) return;
                              setSheet(() => saving = false);
                              messenger.showSnackBar(SnackBar(
                                  content: Text(formatUserError(e, s))));
                            }
                          },
                    child: Text(
                        group.hasCourse ? 'Заменить курс' : 'Привязать курс'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _CenterGroupOption {
  const _CenterGroupOption({
    required this.centerId,
    required this.centerName,
    required this.group,
  });

  final int centerId;
  final String centerName;
  final TeacherGroup group;
}

/// Шторка «Привязать к группе» для выбранного курса по прототипу.
/// Возвращает ID группы, к которой курс был привязан, или `null`.
Future<int?> showAttachGroupsForCourseSheet(
  BuildContext context,
  AppState app, {
  required Course course,
}) async {
  final s = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  if (!course.canAttach) return null;

  final options = <_CenterGroupOption>[];
  try {
    if (course.isPersonal) {
      final across = await app.teaching.groupsAcrossCenters();
      for (final cg in across) {
        for (final g in cg.groups) {
          options.add(_CenterGroupOption(
            centerId: cg.centerId,
            centerName: cg.centerName,
            group: g,
          ));
        }
      }
    } else if (course.centerId != null) {
      final list = await app.teaching.groupsOf(course.centerId!);
      for (final g in list) {
        options.add(_CenterGroupOption(
          centerId: course.centerId!,
          centerName: course.centerName,
          group: g,
        ));
      }
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    return null;
  }
  if (!context.mounted) return null;

  int? selectedGroupId;
  var saving = false;

  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final cs = Theme.of(ctx).colorScheme;
        final picked = options
            .where((o) => o.group.id == selectedGroupId)
            .firstOrNull;
        final oldTitle = picked != null &&
                picked.group.hasCourse &&
                picked.group.courseId != course.id
            ? picked.group.course
            : null;

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Привязать к группе',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    course.title,
                    style: TextStyle(fontSize: 12.5, color: ctx.inkSubtle),
                  ),
                  const SizedBox(height: 14),
                  if (options.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'У вас пока нет групп',
                        style: TextStyle(fontSize: 13, color: ctx.inkSubtle),
                      ),
                    )
                  else
                    for (final o in options)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: o.group.id == selectedGroupId
                              ? ctx.infoBg.withValues(alpha: 0.65)
                              : cs.surface,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            key: ValueKey('att-group-${o.group.id}'),
                            borderRadius: BorderRadius.circular(14),
                            onTap: () =>
                                setSheet(() => selectedGroupId = o.group.id),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: o.group.id == selectedGroupId
                                      ? cs.primary
                                      : EduStyle.cardBorder(ctx),
                                  width:
                                      o.group.id == selectedGroupId ? 1.4 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    o.group.id == selectedGroupId
                                        ? Icons.radio_button_checked
                                        : Icons.radio_button_unchecked,
                                    size: 22,
                                    color: o.group.id == selectedGroupId
                                        ? cs.primary
                                        : ctx.inkSubtle,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          o.group.name,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          '${course.isPersonal ? '${o.centerName} · ' : ''}'
                                          '${!o.group.hasCourse ? 'курс не привязан' : o.group.courseId == course.id ? 'этот курс уже привязан' : 'сейчас: ${o.group.course}'}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: ctx.inkSubtle,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (o.group.id == selectedGroupId)
                                    Icon(Icons.check,
                                        size: 20, color: cs.primary),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  if (oldTitle != null) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: ctx.warningBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              size: 16, color: ctx.warningFg),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Курс «$oldTitle» будет откреплён. Собственные материалы и результаты группы сохранятся.',
                              style: TextStyle(
                                fontSize: 12,
                                color: ctx.warningFg,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const Key('att-go'),
                    onPressed: saving || picked == null
                        ? null
                        : () async {
                            setSheet(() => saving = true);
                            try {
                              if (app.session?.tenantId != picked.centerId) {
                                await app.switchTeacherCenter(picked.centerId);
                              }
                              await app.setGroupCourse(
                                groupId: picked.group.id,
                                courseId: course.id,
                              );
                              if (!ctx.mounted) return;
                              messenger.showSnackBar(SnackBar(
                                content: Text(
                                    'Курс «${course.title}» привязан к группе «${picked.group.name}»'),
                              ));
                              Navigator.pop(ctx, picked.group.id);
                            } catch (e) {
                              if (!ctx.mounted) return;
                              setSheet(() => saving = false);
                              messenger.showSnackBar(SnackBar(
                                  content: Text(formatUserError(e, s))));
                            }
                          },
                    child:
                        Text(oldTitle != null ? 'Заменить курс' : 'Привязать'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Шторка подтверждения открепления курса от группы по прототипу (`detachSheetHtml`).
Future<bool?> showDetachCourseSheet(
  BuildContext context,
  AppState app, {
  required TeacherGroup group,
  int? ownItemsCount,
}) async {
  if (!group.hasCourse) return false;
  final s = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  var ownCount = ownItemsCount ?? 0;
  if (ownItemsCount == null) {
    try {
      final topics = await app.materials.topics(groupId: group.id);
      for (final t in topics) {
        ownCount += t.items.where((i) => i.isOwn).length;
      }
    } catch (_) {}
  }
  if (!context.mounted) return null;

  var saving = false;
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Открепить курс?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                '${group.name} · ${group.course}',
                style: TextStyle(fontSize: 12.5, color: ctx.inkSubtle),
              ),
              const SizedBox(height: 10),
              Text(
                'Уроки и материалы курса скроются от учеников. Собственные материалы ($ownCount) и результаты группы сохранятся и вернутся вместе с курсом.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: ctx.inkSubtle,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('confirmDetach'),
                onPressed: saving
                    ? null
                    : () async {
                        setSheet(() => saving = true);
                        try {
                          await app.setGroupCourse(
                            groupId: group.id,
                            courseId: null,
                          );
                          if (!ctx.mounted) return;
                          messenger.showSnackBar(SnackBar(
                            content: Text(
                                'Курс откреплён от группы «${group.name}». Собственные материалы сохранены.'),
                          ));
                          Navigator.pop(ctx, true);
                        } catch (e) {
                          if (!ctx.mounted) return;
                          setSheet(() => saving = false);
                          messenger.showSnackBar(
                              SnackBar(content: Text(formatUserError(e, s))));
                        }
                      },
                child: const Text('Открепить'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Отмена'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Карточка «Курс группы»: название, «Прикрепить / Заменить», «Открепить».
class GroupCourseCard extends StatelessWidget {
  const GroupCourseCard({
    super.key,
    required this.appState,
    required this.group,
  });

  final AppState appState;
  final TeacherGroup group;

  @override
  Widget build(BuildContext context) {
    // Карточка живёт на отдельном экране без собственной подписки: берём свежую группу из состояния.
    return AnimatedBuilder(
      animation: appState,
      builder: (context, _) {
        final fresh = appState.groups.where((g) => g.id == group.id);
        return _card(context, fresh.isEmpty ? group : fresh.first);
      },
    );
  }

  Widget _card(BuildContext context, TeacherGroup group) {
    final s = L10n.of(context);
    return Card(
      key: const Key('groupCourseCard'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.menu_book_outlined, color: context.infoFg),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.groupCourseTitle,
                          style: TextStyle(
                              fontSize: 12, color: context.inkSubtle)),
                      Text(
                        group.hasCourse ? group.course : s.courseNotAttached,
                        key: const Key('groupCourseName'),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  key: const Key('pickGroupCourse'),
                  onPressed: () =>
                      showAttachCourseSheet(context, appState, group: group),
                  child: Text(group.hasCourse
                      ? s.replaceCourseAction
                      : s.attachCourseAction),
                ),
                if (group.hasCourse)
                  TextButton(
                    key: const Key('detachGroupCourse'),
                    onPressed: () =>
                        showDetachCourseSheet(context, appState, group: group),
                    child: Text(s.detachCourseAction),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Ссылка из карточки группы на вкладку «Материалы» с фильтром по этой группе.
class GroupMaterialsLink extends StatelessWidget {
  const GroupMaterialsLink({
    super.key,
    required this.groupName,
    required this.course,
    required this.hasCourse,
    required this.onOpen,
  });

  final String groupName;
  final String course;
  final bool hasCourse;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.groupMaterialsHint,
                style: TextStyle(fontSize: 13, color: context.inkSubtle)),
            if (onOpen != null) ...[
              const SizedBox(height: 10),
              FilledButton.icon(
                key: const Key('openGroupMaterials'),
                onPressed: onOpen,
                icon: const Icon(Icons.folder_copy_outlined, size: 18),
                label: Text(s.openGroupMaterialsAction),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// В карточке курса: группы преподавателя и кнопки «Прикрепить / Открепить».
class CourseGroupsSection extends StatelessWidget {
  const CourseGroupsSection({
    super.key,
    required this.appState,
    required this.course,
  });

  final AppState appState;
  final Course course;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    if (!course.canAttach) {
      if (course.isMineInCenter) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          course.archived
              ? 'Курс в архиве: привязка к группам отключена.'
              : 'Центр не разрешил использовать этот курс в группах.',
          key: const Key('courseCannotAttach'),
          style: TextStyle(fontSize: 12, color: context.inkSubtle),
        ),
      );
    }
    final here = appState.session?.tenantId;
    if (!course.isPersonal && course.centerId != here) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(s.courseOtherCenterHint(course.centerName),
            key: const Key('courseOtherCenter'),
            style: TextStyle(fontSize: 12, color: context.inkSubtle)),
      );
    }
    final groups = appState.groups;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text(s.courseGroupsTitle,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        if (groups.isEmpty)
          Text(s.noGroupsInCenter, style: TextStyle(color: context.inkSubtle))
        else
          DecoratedBox(
            decoration: EduStyle.cardDecoration(context),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(LiniyaRadii.card),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final g in groups)
                    ListTile(
                      key: Key('course-group-${g.id}'),
                      title: Text(g.name),
                      subtitle: g.courseId == course.id
                          ? Text(s.attachedBadge,
                              style: TextStyle(
                                  color: context.successFg,
                                  fontWeight: FontWeight.w600))
                          : (g.hasCourse ? Text(g.course) : null),
                      trailing: g.courseId == course.id
                          ? TextButton(
                              key: Key('detach-${g.id}'),
                              onPressed: () => changeGroupCourse(
                                  context, appState,
                                  group: g, course: null),
                              child: Text(s.detachCourseAction),
                            )
                          : OutlinedButton(
                              key: Key('attach-${g.id}'),
                              onPressed: () => changeGroupCourse(
                                  context, appState,
                                  group: g, course: course),
                              child: Text(g.hasCourse
                                  ? s.replaceCourseAction
                                  : s.attachCourseAction),
                            ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
