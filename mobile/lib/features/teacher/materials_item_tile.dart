import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';

/// Действия над элементом из меню «⋮».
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
}

IconData contentIcon(ContentItem i) => switch (i.kind) {
      ContentKind.quiz => Icons.quiz_outlined,
      ContentKind.assignment => i.assignmentKind == AssignmentKind.practice
          ? Icons.edit_note
          : Icons.assignment_outlined,
      ContentKind.material => switch (i.format) {
          MaterialFormat.pdf => Icons.picture_as_pdf_outlined,
          MaterialFormat.video => Icons.play_circle_outline,
          MaterialFormat.slides => Icons.slideshow_outlined,
          MaterialFormat.audio => Icons.headphones_outlined,
          _ => Icons.link,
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
    final value = showSubmission ? p.submitted / p.total : p.opened / p.total;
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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LiniyaProgressBar(value: value, height: 5),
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
  });

  final ContentEntry entry;
  final ItemProgress? progress;
  final void Function(ItemAction action) onAction;
  final bool showTopic;
  final bool hideGroupBadge;
  final bool embeddedInTopic;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final i = entry.item;
    final scheduled = i.status == PublishStatus.published &&
        i.openAt != null &&
        i.openAt!.isAfter(DateTime.now());
    final kindLine = switch (i.kind) {
      ContentKind.material =>
        '${s.kindMaterial} · ${s.formatLabel(i.format?.name ?? 'link')}',
      ContentKind.assignment =>
        '${s.kindAssignment} · ${s.assignmentKindLabel(i.assignmentKind?.name ?? 'homework')}',
      ContentKind.quiz => s.kindQuiz,
    };
    final chips = <String>[
      s.publishStatusLabel(i.status.name),
      if (scheduled) s.opensOn(s.formatDate(i.openAt!)),
      if (i.dueAt != null) s.dueOn(s.formatDate(i.dueAt!)),
    ];
    final archived = i.status == PublishStatus.archived;
    final isAssignmentOrQuiz =
        i.kind == ContentKind.assignment || i.kind == ContentKind.quiz;

    final inner = InkWell(
      borderRadius: embeddedInTopic
          ? BorderRadius.circular(12)
          : BorderRadius.circular(LiniyaRadii.card),
      onTap: () => onAction(ItemAction.open),
      child: Padding(
        padding: embeddedInTopic
            ? const EdgeInsets.fromLTRB(12, 10, 4, 10)
            : const EdgeInsets.fromLTRB(12, 10, 4, 10),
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
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusPill(
                        status: switch (i.status) {
                          PublishStatus.published => LiniyaStatus.published,
                          PublishStatus.archived => LiniyaStatus.archived,
                          _ => LiniyaStatus.draft,
                        },
                        label: chips.first,
                      ),
                      if (!hideGroupBadge && isAssignmentOrQuiz)
                        Container(
                          key: ValueKey('group-badge-${i.id}'),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: context.infoBg,
                            borderRadius:
                                BorderRadius.circular(LiniyaRadii.chip),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.groups_outlined,
                                  size: 12, color: context.infoFg),
                              const SizedBox(width: 4),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 160),
                                child: Text(
                                  entry.topic.groupName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: context.infoFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (chips.length > 1)
                        Text(
                          chips.skip(1).join(' · '),
                          style:
                              TextStyle(fontSize: 11.5, color: context.inkSubtle),
                        ),
                    ],
                  ),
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
            PopupMenuButton<ItemAction>(
              key: ValueKey('item-menu-${i.id}'),
              onSelected: onAction,
              icon: Icon(Icons.more_vert, size: 19, color: context.inkSubtle),
              itemBuilder: (_) => [
                if (i.kind == ContentKind.assignment)
                  PopupMenuItem(
                      value: ItemAction.open, child: Text(s.actionProgress)),
                if (i.kind != ContentKind.quiz)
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
      child: Card(child: inner),
    );
  }
}
