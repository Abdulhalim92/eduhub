import 'package:flutter/material.dart';

import '../../app/design/paginated_list.dart';
import '../../app/tabbed_shell.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'lesson_journal_screen.dart';
import 'today_screen.dart';

/// Экран списка занятий дня (#5): открывается по тапу на сводную карточку
/// вкладки «Сегодня». Отдельная страница с «Назад»; нижнее меню остаётся,
/// т.к. переход идёт в навигаторе вкладки. Карточку рисует общий
/// [teacherLessonCard], открытие журнала — тот же путь, что на «Сегодня».
class DayLessonsScreen extends StatefulWidget {
  const DayLessonsScreen({
    super.key,
    required this.appState,
    required this.title,
    required this.slots,
  });

  final AppState appState;
  final String title;
  final List<LessonSlot> slots;

  @override
  State<DayLessonsScreen> createState() => _DayLessonsScreenState();
}

class _DayLessonsScreenState extends State<DayLessonsScreen> {
  bool _opening = false;

  Future<void> _openSlot(LessonSlot slot) async {
    if (_opening) return;
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _opening = true);
    try {
      final detail = await widget.appState.openOrLoadLesson(slot);
      final matched = widget.appState.groups.where((g) => g.id == slot.groupId);
      final group = matched.isNotEmpty ? matched.first : null;
      if (!mounted) return;
      await pushFullScreen<void>(
        context,
        (_) => LessonJournalScreen(
          appState: widget.appState,
          initialDetail: detail,
          groupName: slot.groupName,
          courseName: slot.courseName,
          gradeScale: group?.gradeScale ?? 5,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(formatUserError(e, s))),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: AnimatedBuilder(
        animation: widget.appState,
        builder: (context, _) {
          if (widget.slots.isEmpty) {
            return EmptyStateIllustration(
              title: s.noLessonsToday,
              subtitle: s.tr3(
                'На выбранный период занятий нет.',
                'Барои давраи интихобшуда дарс нест.',
                'No lessons for the selected period.',
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              PaginatedSection<LessonSlot>(
                items: widget.slots,
                resetKey: widget.title,
                itemBuilder: (context, slot, _) => teacherLessonCard(
                  context,
                  s,
                  cs,
                  slot,
                  () => _openSlot(slot),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
