import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Прикрепление курса центра к группе и открепление (LRN-TCH-030, BR-042).
/// Возвращает true, если курс группы изменился.
Future<bool> changeGroupCourse(
  BuildContext context,
  AppState app, {
  required TeacherGroup group,
  required Course? course, // null — открепить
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

/// Карточка «Курс группы»: название, «Прикрепить / Заменить», «Открепить».
class GroupCourseCard extends StatelessWidget {
  const GroupCourseCard({super.key, required this.appState, required this.group});

  final AppState appState;
  final TeacherGroup group;

  Future<void> _pick(BuildContext context, TeacherGroup group) async {
    final s = L10n.of(context);
    List<Course> courses;
    try {
      courses = await appState.listCenterCourses(appState.session!.tenantId);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
      }
      return;
    }
    if (!context.mounted) return;
    final picked = await showModalBottomSheet<Course>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(s.pickCourseTitle,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            ),
            if (courses.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Text(s.noCenterCourses,
                    key: const Key('noCenterCourses'),
                    style: TextStyle(color: ctx.inkSubtle)),
              )
            else
              for (final c in courses)
                ListTile(
                  key: Key('pick-course-${c.id}'),
                  leading: const Icon(Icons.menu_book_outlined),
                  title: Text(c.title),
                  subtitle: Text(c.subject),
                  trailing: c.id == group.courseId
                      ? Icon(Icons.check_circle, color: ctx.successFg)
                      : null,
                  onTap: () => Navigator.pop(ctx, c),
                ),
          ],
        ),
      ),
    );
    if (picked == null || picked.id == group.courseId || !context.mounted) return;
    await changeGroupCourse(context, appState, group: group, course: picked);
  }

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
                          style: TextStyle(fontSize: 12, color: context.inkSubtle)),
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
                  onPressed: () => _pick(context, group),
                  child: Text(group.hasCourse
                      ? s.replaceCourseAction
                      : s.attachCourseAction),
                ),
                if (group.hasCourse)
                  TextButton(
                    key: const Key('detachGroupCourse'),
                    onPressed: () => changeGroupCourse(context, appState,
                        group: group, course: null),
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

/// В карточке курса центра: группы преподавателя этого центра и кнопки «Прикрепить / Открепить».
class CourseGroupsSection extends StatelessWidget {
  const CourseGroupsSection({super.key, required this.appState, required this.course});

  final AppState appState;
  final Course course;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    if (course.isPersonal) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(s.attachNeedsTransfer,
            key: const Key('attachNeedsTransfer'),
            style: TextStyle(fontSize: 12, color: context.inkSubtle)),
      );
    }
    final here = appState.session?.tenantId;
    if (course.centerId != here) {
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
          Card(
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
                            onPressed: () => changeGroupCourse(context, appState,
                                group: g, course: null),
                            child: Text(s.detachCourseAction),
                          )
                        : OutlinedButton(
                            key: Key('attach-${g.id}'),
                            onPressed: () => changeGroupCourse(context, appState,
                                group: g, course: course),
                            child: Text(g.hasCourse
                                ? s.replaceCourseAction
                                : s.attachCourseAction),
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
