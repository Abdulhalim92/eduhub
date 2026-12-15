import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../data/models/course_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import 'materials_edu_style.dart';
import 'my_courses_screen.dart' show courseLevelLabel;

/// Фото-обложка курса. Если у курса задан `coverKey`, берётся соответствующее
/// фото; иначе подбирается по предмету и названию (`coverAssetFor`).
String courseCoverPath(Course c) => c.coverKey.isNotEmpty
    ? EduStyle.courseCoverAsset(c)
    : coverAssetFor('${c.subject} ${c.title}');

/// Карточка курса в «Моих курсах» и «Каталоге центра» (эскиз `MyCourses` /
/// `Catalog`): фото 84×84, название, «предмет · уровень», автор, значки
/// («группа: …», «передан в центр …», «разрешено вам»), статистика, теги,
/// звёздочка избранного и быстрый просмотр.
class CourseLibraryCard extends StatelessWidget {
  const CourseLibraryCard({
    super.key,
    required this.course,
    required this.onTap,
    this.attachedGroups = const [],
    this.favorite = false,
    this.allowedBadge = false,
    this.onToggleFavorite,
    this.onPreview,
    this.onTagTap,
  });

  final Course course;
  final VoidCallback onTap;
  final List<String> attachedGroups;
  final bool favorite;

  /// Показать значок «разрешено вам» (каталог центра, курс выдан преподавателю).
  final bool allowedBadge;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onPreview;
  final void Function(String tag)? onTagTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final rawTags = course.tags.isNotEmpty
        ? course.tags
        : <String>[
            if (course.subject.trim().isNotEmpty) course.subject.trim(),
            courseLevelLabel(s, course.level),
          ];
    final shownTags = rawTags.take(3).toList(growable: false);
    final extraTags = rawTags.length - shownTags.length;
    final lessonsCnt = course.lessonCount;
    final itemsCnt = course.itemCount;
    final testsCnt = course.tests.length;
    final statsLabel = s.tr3(
      '$lessonsCnt ${EduStyle.plural(lessonsCnt, 'урок', 'урока', 'уроков')} · $itemsCnt эл.${testsCnt > 0 ? ' · $testsCnt ${EduStyle.plural(testsCnt, 'тест', 'теста', 'тестов')}' : ''}',
      '$lessonsCnt дарс · $itemsCnt унс.${testsCnt > 0 ? ' · $testsCnt санҷиш' : ''}',
      '$lessonsCnt lessons · $itemsCnt items${testsCnt > 0 ? ' · $testsCnt tests' : ''}',
    );
    final badges = <Widget>[
      if (allowedBadge)
        EduBadge(
          key: Key('course-allowed-${course.id}'),
          text: s.matAllowedForYou,
          icon: Icons.verified_outlined,
          backgroundColor: context.successBg,
          foregroundColor: context.successFg,
          maxWidth: 260,
        ),
      for (final t in course.transfers)
        EduBadge(
          text: s.transferredToCenter(t.centerName),
          icon: Icons.send_rounded,
          backgroundColor: context.successBg,
          foregroundColor: context.successFg,
          maxWidth: 260,
        ),
      if (!course.isPersonal && course.transferStatus != null)
        EduBadge(
          text: course.isMineInCenter
              ? s.tr3('моя копия в центре', 'нусхаи ман дар марказ',
                  'my center copy')
              : s.transferredFromTeacher,
          icon: Icons.person_outline,
          backgroundColor: context.successBg,
          foregroundColor: context.successFg,
          maxWidth: 260,
        ),
      for (final g in attachedGroups)
        EduBadge(
          key: Key('course-group-badge-${course.id}'),
          text: s.matGroupBadge(g),
          icon: Icons.groups_outlined,
          backgroundColor: context.infoBg,
          foregroundColor: context.infoFg,
          maxWidth: 260,
        ),
      if (course.archived)
        EduBadge(
          text: s.tr3('В архиве', 'Дар бойгонӣ', 'Archived'),
          icon: Icons.archive_outlined,
          backgroundColor: context.hairline,
          foregroundColor: context.inkSubtle,
        ),
    ];
    return DecoratedBox(
      decoration: EduStyle.cardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(LiniyaRadii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('course-card-${course.id}'),
          borderRadius: BorderRadius.circular(LiniyaRadii.card),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CourseCover(
                  asset: courseCoverPath(course),
                  size: 84,
                  radius: 14,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.title,
                        style: const TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${course.subject} · ${courseLevelLabel(s, course.level)}',
                        style:
                            TextStyle(fontSize: 12.5, color: context.inkSubtle),
                      ),
                      Text(
                        s.courseAuthor(course.authorName),
                        style:
                            TextStyle(fontSize: 12, color: context.inkSubtle),
                      ),
                      if (badges.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, runSpacing: 4, children: badges),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.menu_book_outlined,
                              size: 13, color: context.inkSubtle),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              statsLabel,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12, color: context.inkSubtle),
                            ),
                          ),
                        ],
                      ),
                      if (onTagTap != null && shownTags.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 5,
                          runSpacing: 4,
                          children: [
                            for (final tag in shownTags)
                              InkWell(
                                borderRadius: BorderRadius.circular(7),
                                onTap: () => onTagTap!(tag),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: EduStyle.courseTagBg(context),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    tag,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: EduStyle.courseTagFg(context),
                                    ),
                                  ),
                                ),
                              ),
                            if (extraTags > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: context.hairline,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  '+$extraTags',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: context.inkSubtle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (onToggleFavorite != null || onPreview != null)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (onToggleFavorite != null)
                        IconButton(
                          key: ValueKey('course-fav-${course.id}'),
                          tooltip:
                              favorite ? s.matFavoriteRemove : s.matFavoriteAdd,
                          onPressed: onToggleFavorite,
                          visualDensity: VisualDensity.compact,
                          constraints:
                              const BoxConstraints(minWidth: 34, minHeight: 34),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            favorite ? Icons.star : Icons.star_border,
                            size: 20,
                            color:
                                EduStyle.starColor(context, active: favorite),
                          ),
                        ),
                      if (onPreview != null)
                        IconButton(
                          key: ValueKey('course-preview-${course.id}'),
                          tooltip: s.matPreview,
                          onPressed: onPreview,
                          visualDensity: VisualDensity.compact,
                          constraints:
                              const BoxConstraints(minWidth: 34, minHeight: 34),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.visibility_outlined,
                            size: 20,
                            color: context.inkSubtle,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
