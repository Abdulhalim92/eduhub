import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/journal/group_stats.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';

/// Карточка группы в списке «Группы» (эскиз Groups): фото-обложка 64×64,
/// название, расписание, курс и нижняя полоса со стеком аватаров, числом
/// учеников и посещаемостью.
///
/// Посещаемость считается по журналу текущего центра ([appState] загружает
/// историю группы один раз и кеширует). Для групп другого центра ([showAttendance]
/// = false) процент не показывается: журнал открыт только в активном центре.
class TeacherGroupCard extends StatelessWidget {
  const TeacherGroupCard({
    super.key,
    required this.appState,
    required this.group,
    required this.onTap,
    this.centerName,
    this.showAttendance = true,
  });

  final AppState appState;
  final TeacherGroup group;
  final VoidCallback onTap;

  /// Название центра: показывается в режиме «все центры».
  final String? centerName;
  final bool showAttendance;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final g = group;
    final tint =
        context.successBg.withValues(alpha: context.isDark ? 0.5 : 0.55);
    return LiniyaCard(
      key: Key('groupCard-${g.id}'),
      onTap: onTap,
      radius: LiniyaRadii.cardLarge,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CourseCover(
                  subject: '${g.name} ${g.course}',
                  size: 64,
                  radius: 18,
                ),
                const SizedBox(width: 14),
                Expanded(child: _info(context, s)),
              ],
            ),
          ),
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(LiniyaRadii.cardLarge - 1),
            ),
            child: Container(
              color: tint,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  LiniyaAvatarStack(
                    names: [for (final st in g.students.take(3)) st.name],
                    size: 30,
                    max: 3,
                    ringColor: Colors.transparent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.studentsCount(g.membersCount),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: context.inkSubtle),
                    ),
                  ),
                  if (showAttendance)
                    GroupAttendanceLabel(appState: appState, groupId: g.id),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _info(BuildContext context, AppStrings s) {
    final g = group;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                g.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 17,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  color: context.ink,
                ),
              ),
            ),
            if (g.isSubstitution) ...[
              const SizedBox(width: 6),
              StatusPill(
                status: LiniyaStatus.warning,
                label: s.substitutionTitle,
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '${g.scheduleLabel} · ${g.startTime}–${g.endTime}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, color: context.inkSubtle),
        ),
        if (centerName != null)
          Text(
            '$centerName · ${g.branch}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: context.inkSubtle),
          ),
        const SizedBox(height: 2),
        Text(
          g.hasCourse ? s.groupCourseLine(g.course) : s.groupCourseNone,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: g.hasCourse ? context.successFg : context.inkSubtle,
          ),
        ),
      ],
    );
  }
}

/// «Посещаемость N%» по журналу группы; пока данные грузятся или их нет — «—».
class GroupAttendanceLabel extends StatelessWidget {
  const GroupAttendanceLabel({
    super.key,
    required this.appState,
    required this.groupId,
  });

  final AppState appState;
  final int groupId;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return FutureBuilder<List<LessonDetail>>(
      future: appState.loadGroupHistory(groupId),
      builder: (context, snap) {
        final pct = snap.hasData ? groupAttendancePct(snap.data!) : null;
        return Text(
          pct == null ? s.attendanceUnknown : s.attendancePct(pct),
          key: Key('groupAttendance-$groupId'),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: pct == null ? context.inkSubtle : context.successFg,
            fontFeatures: LiniyaType.tabular,
          ),
        );
      },
    );
  }
}
