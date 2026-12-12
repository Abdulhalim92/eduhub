import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../data/models/course_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import 'materials_edu_style.dart';

/// Действия над элементом из меню «⋮» / настроек теста.
enum ItemAction {
  open,
  edit,
  duplicate,
  copyTopic,
  preview,
  publish,
  toDraft,
  archive,
  scheduleOpen,
  quizSettings,
}

IconData contentIcon(ContentItem i) => switch (i.kind) {
      ContentKind.quiz => Icons.quiz_outlined,
      ContentKind.assignment => (i.assignmentKind == AssignmentKind.practice ||
              i.uiType == MaterialUiType.practice)
          ? Icons.edit_note
          : Icons.assignment_outlined,
      ContentKind.material => switch (i.uiType) {
          MaterialUiType.note => Icons.description_outlined,
          MaterialUiType.pdf => Icons.picture_as_pdf_outlined,
          MaterialUiType.video => Icons.play_circle_outline,
          MaterialUiType.slides => Icons.slideshow_outlined,
          MaterialUiType.audio => Icons.headphones_outlined,
          _ => switch (i.format) {
              MaterialFormat.pdf => Icons.picture_as_pdf_outlined,
              MaterialFormat.video => Icons.play_circle_outline,
              MaterialFormat.slides => Icons.slideshow_outlined,
              MaterialFormat.audio => Icons.headphones_outlined,
              MaterialFormat.note => Icons.description_outlined,
              _ => Icons.link,
            },
        },
    };

/// Счётчики прогресса. В компактном режиме (`compact: true`) для списка тем —
/// одна лаконичная строка «X/Y открыли» или «X/Y сдано · N на проверке».
class ProgressSummary extends StatelessWidget {
  const ProgressSummary({
    super.key,
    required this.progress,
    this.showSubmission = true,
    this.compact = false,
  });

  final ItemProgress progress;
  final bool showSubmission;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final p = progress;
    if (p.total == 0) return const SizedBox.shrink();
    final value = (showSubmission ? p.submitted / p.total : p.opened / p.total)
        .clamp(0.0, 1.0);
    if (compact) {
      final base = showSubmission
          ? s.tr3(
              '${p.submitted}/${p.total} сдали',
              '${p.submitted}/${p.total} супориданд',
              '${p.submitted}/${p.total} submitted',
            )
          : s.tr3(
              '${p.opened}/${p.total} открыли',
              '${p.opened}/${p.total} кушоданд',
              '${p.opened}/${p.total} opened',
            );
      final toReview = showSubmission && p.toReview > 0
          ? s.tr3(
              ' · ${p.toReview} на проверке',
              ' · ${p.toReview} барои санҷиш',
              ' · ${p.toReview} to review',
            )
          : null;
      final barColors = context.isDark
          ? const [LiniyaColors.brandBright, LiniyaColors.darkBrand]
          : const [Color(0xFF22A06A), LiniyaColors.brand];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 6,
              width: double.infinity,
              color: context.hairline,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: value,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(colors: barColors),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              text: base,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: context.inkSubtle,
              ),
              children: [
                if (toReview != null)
                  TextSpan(
                    text: toReview,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: context.warningFg,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiniyaProgressBar(value: value, height: 6),
        const SizedBox(height: 4),
        Wrap(
          spacing: 10,
          children: [
            _t(context, s.progressOpened(p.opened)),
            if (showSubmission) ...[
              _t(context, s.progressSubmitted(p.submitted)),
              _t(context, s.progressGraded(p.graded)),
              _t(context, s.progressMissing(p.notSubmitted)),
            ],
          ],
        ),
      ],
    );
  }

  Widget _t(BuildContext context, String text) => Text(text,
      style: TextStyle(fontSize: 12, color: context.inkSubtle));
}

/// Строка элемента в списке «Материалов».
/// При [embeddedInTopic] рендерится как строка внутри карточки-аккордеона темы.
class ContentItemTile extends StatelessWidget {
  const ContentItemTile({
    super.key,
    required this.entry,
    required this.progress,
    required this.onAction,
    this.showTopic = false,
    this.hideGroupBadge = false,
    this.embeddedInTopic = false,
    this.quizCourseTitle,
  });

  final ContentEntry entry;
  final ItemProgress? progress;
  final void Function(ItemAction action) onAction;
  final bool showTopic;
  final bool hideGroupBadge;
  final bool embeddedInTopic;
  final String? quizCourseTitle;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final i = entry.item;
    final scheduled = i.status == PublishStatus.published &&
        i.openAt != null &&
        i.openAt!.isAfter(DateTime.now());
    final kindLine = switch (i.kind) {
      ContentKind.material =>
        '${s.kindMaterial} · ${s.formatLabel(i.format?.name ?? i.uiType?.name ?? 'link')}',
      ContentKind.assignment =>
        '${s.kindAssignment} · ${s.assignmentKindLabel(i.assignmentKind?.name ?? 'homework')}',
      ContentKind.quiz => s.kindQuiz,
    };
    final showStatusPill = i.status != PublishStatus.published;
    final cfgLine = i.kind == ContentKind.quiz
        ? EduStyle.quizCfgText(i.quizConfig)
        : '';
    final metaNotes = <String>[
      if (scheduled) s.opensOn(s.formatDate(i.openAt!)),
      if (i.dueAt != null) s.dueOn(s.formatDate(i.dueAt!)),
      if (cfgLine.isNotEmpty) cfgLine,
    ];
    final archived = i.status == PublishStatus.archived;
    final isAssignmentOrQuiz =
        i.kind == ContentKind.assignment || i.kind == ContentKind.quiz;
    final isQuiz = i.kind == ContentKind.quiz;

    final quizBadgeText = i.isQuizCopy
        ? 'копия для группы'
        : (quizCourseTitle != null && quizCourseTitle!.isNotEmpty)
            ? 'из курса «$quizCourseTitle»'
            : 'собственный тест';

    final hasMeta = showStatusPill ||
        isQuiz ||
        i.isOwn ||
        (!hideGroupBadge && isAssignmentOrQuiz) ||
        metaNotes.isNotEmpty;

    final inner = InkWell(
      borderRadius: embeddedInTopic
          ? BorderRadius.circular(12)
          : BorderRadius.circular(LiniyaRadii.card),
      onTap: () => onAction(ItemAction.open),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 12),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: archived
                      ? context.hairline
                      : isAssignmentOrQuiz
                          ? context.warningBg
                          : context.infoBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  contentIcon(i),
                  size: 20,
                  color: archived
                      ? context.inkSubtle
                      : isAssignmentOrQuiz
                          ? context.warningFg
                          : context.accent,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      decoration: archived ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    showTopic
                        ? '$kindLine · ${entry.topic.title} · ${entry.topic.groupName}'
                        : kindLine,
                    style: TextStyle(fontSize: 12, color: context.inkSubtle),
                  ),
                  if (hasMeta) ...[
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (showStatusPill)
                          StatusPill(
                            status: i.status == PublishStatus.archived
                                ? LiniyaStatus.archived
                                : LiniyaStatus.draft,
                            label: s.publishStatusLabel(i.status.name),
                          ),
                        if (isQuiz)
                          EduBadge(
                            key: ValueKey('quiz-badge-${i.id}'),
                            icon: i.isQuizCopy
                                ? Icons.content_copy
                                : (quizCourseTitle != null &&
                                        quizCourseTitle!.isNotEmpty)
                                    ? Icons.link
                                    : Icons.person_outline,
                            text: quizBadgeText,
                          ),
                        if (i.isOwn)
                          EduBadge(
                            key: ValueKey('own-badge-${i.id}'),
                            icon: Icons.person_outline,
                            text: 'мой материал',
                            backgroundColor: context.infoBg,
                            foregroundColor: context.infoFg,
                          ),
                        if (!hideGroupBadge && isAssignmentOrQuiz)
                          EduBadge(
                            key: ValueKey('group-badge-${i.id}'),
                            icon: Icons.groups_outlined,
                            text: entry.topic.groupName,
                            backgroundColor: context.infoBg,
                            foregroundColor: context.infoFg,
                            maxWidth: 160,
                          ),
                        if (metaNotes.isNotEmpty)
                          Text(
                            metaNotes.join(' · '),
                            style: TextStyle(
                                fontSize: 11.5, color: context.inkSubtle),
                          ),
                      ],
                    ),
                  ],
                  if (progress != null &&
                      progress!.total > 0 &&
                      i.status == PublishStatus.published &&
                      !scheduled) ...[
                    const SizedBox(height: 7),
                    ProgressSummary(
                      progress: progress!,
                      showSubmission: i.kind != ContentKind.material,
                      compact: true,
                    ),
                  ],
                ],
              ),
            ),
            if (isQuiz)
              IconButton(
                key: ValueKey('item-menu-${i.id}'),
                onPressed: () => onAction(ItemAction.quizSettings),
                icon: Icon(Icons.tune, size: 19, color: context.inkSubtle),
                tooltip: 'Настройки теста',
              )
            else
              PopupMenuButton<ItemAction>(
                key: ValueKey('item-menu-${i.id}'),
                onSelected: onAction,
                icon: Icon(Icons.more_vert, size: 19, color: context.inkSubtle),
                itemBuilder: (_) => [
                  if (i.kind == ContentKind.assignment)
                    PopupMenuItem(
                        value: ItemAction.open, child: Text(s.actionProgress))
                  else
                    PopupMenuItem(
                      value: ItemAction.open,
                      child: Text(s.tr3(
                          'Открыть материал', 'Кушодани мавод', 'Open item')),
                    ),
                  PopupMenuItem(
                      value: ItemAction.edit, child: Text(s.actionEdit)),
                  PopupMenuItem(
                      value: ItemAction.duplicate,
                      child: Text(s.actionDuplicate)),
                  if (i.status != PublishStatus.published)
                    PopupMenuItem(
                        value: ItemAction.publish, child: Text(s.actionPublish)),
                  if (i.status == PublishStatus.published)
                    PopupMenuItem(
                        value: ItemAction.toDraft, child: Text(s.actionToDraft)),
                  PopupMenuItem(
                      value: ItemAction.scheduleOpen,
                      child: Text(s.actionScheduleOpen)),
                  if (i.status != PublishStatus.archived)
                    PopupMenuItem(
                        value: ItemAction.archive, child: Text(s.actionArchive)),
                ],
              ),
          ],
        ),
      ),
    );

    if (embeddedInTopic) {
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.hairline)),
        ),
        child: inner,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
        decoration: EduStyle.cardDecoration(context),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(LiniyaRadii.card),
          clipBehavior: Clip.antiAlias,
          child: inner,
        ),
      ),
    );
  }
}
