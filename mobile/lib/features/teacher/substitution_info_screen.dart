import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/journal/schedule_logic.dart' show slotEndTime;
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';

/// «Подробнее о замене»: что за урок, когда и где, и правила замены.
/// Имя основного преподавателя и время предупреждения администратора сервер
/// пока не отдаёт, поэтому экран показывает только известные данные.
class SubstitutionInfoScreen extends StatelessWidget {
  const SubstitutionInfoScreen({
    super.key,
    required this.slot,
    required this.onOpenJournal,
  });

  final LessonSlot slot;

  /// Открыть журнал урока (кнопка внизу).
  final VoidCallback onOpenJournal;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final end = slotEndTime(slot.startTime, slot.durationMin);
    final parsed = DateTime.tryParse(slot.date);
    final dateText = parsed == null
        ? slot.date
        : '${parsed.day} ${s.monthShort(parsed.month)}';
    final where = [
      '$dateText · ${slot.startTime}–$end',
      if (slot.branchName.isNotEmpty) slot.branchName,
    ].join(' · ');
    final points = [
      s.substitutionPoint1,
      s.substitutionPoint2,
      s.substitutionPoint3,
    ];
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.substitutionTitle,
            subtitle: slot.groupName,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              children: [
                LiniyaCard(
                  radius: LiniyaRadii.cardLarge,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SubjectBadge(subject: slot.courseName, size: 56),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  slot.groupName,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: context.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  where,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: context.inkSubtle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: StatusPill(
                          status: LiniyaStatus.warning,
                          label: s.substitutionLabel,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                LiniyaCard(
                  radius: LiniyaRadii.cardLarge,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.substitutionKnowTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: context.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final p in points)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('•  ',
                                  style: TextStyle(color: context.inkSubtle)),
                              Expanded(
                                child: Text(
                                  p,
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.4,
                                    color: context.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          LiniyaActionBar(
            children: [
              LiniyaButton(
                key: const Key('substitutionOpenJournal'),
                label: s.openJournalAction,
                icon: Icons.menu_book_outlined,
                expanded: true,
                onPressed: onOpenJournal,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
