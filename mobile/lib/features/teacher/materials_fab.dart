import 'package:flutter/material.dart';

import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';

/// Выбор урока (темы) группы, в который добавляется материал по кнопке
/// «+ Материал». Тема не создаётся: у группы без курса тем нет. Если подходит
/// ровно одна тема, она возвращается без вопроса; `null` — отмена или тем нет.
Future<Topic?> pickTopicForNewMaterial(
  BuildContext context,
  List<Topic> topics,
) async {
  if (topics.isEmpty) return null;
  if (topics.length == 1) return topics.first;
  final s = L10n.of(context);
  return showModalBottomSheet<Topic>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                s.topicLabel,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
            for (final t in topics)
              ListTile(
                key: ValueKey('fab-topic-${t.id}'),
                leading: const Icon(Icons.menu_book_outlined),
                title: Text(t.title),
                subtitle: Text(t.groupName),
                onTap: () => Navigator.pop(ctx, t),
              ),
          ],
        ),
      ),
    ),
  );
}
