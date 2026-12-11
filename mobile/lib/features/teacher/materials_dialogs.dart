import 'package:flutter/material.dart';

import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'quiz_builder_screen.dart';

/// Диалоги и листы вкладки «Материалы»: выбор группы, темы, теста, дата открытия,
/// редактор темы и материала. Вынесены из экрана списка, чтобы он не разрастался.

/// Выбор группы из [groups] (кроме [excludeGroupId]). null — отмена.
Future<TeacherGroup?> pickGroup(
  BuildContext context,
  List<TeacherGroup> groups, {
  int? excludeGroupId,
}) {
  final s = L10n.of(context);
  final list = [
    for (final g in groups)
      if (g.id != excludeGroupId) g,
  ];
  return showModalBottomSheet<TeacherGroup>(
    context: context,
    builder: (ctx) => SafeArea(
      child: list.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text(s.noOtherGroups),
            )
          : ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(s.chooseGroup,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                for (final g in list)
                  ListTile(
                    leading: const Icon(Icons.groups_outlined),
                    title: Text(g.name),
                    subtitle: Text(g.course),
                    onTap: () => Navigator.pop(ctx, g),
                  ),
              ],
            ),
    ),
  );
}

/// Выбор темы для нового элемента; «Новая тема» создаёт тему на месте.
/// При переданном [groupId] показываются только темы выбранной группы.
Future<Topic?> pickTopic(
  BuildContext context,
  AppState app, {
  int? groupId,
}) async {
  final s = L10n.of(context);
  List<Topic> topics;
  try {
    topics = await app.materials.topics(groupId: groupId);
  } catch (e) {
    if (context.mounted) _snack(context, formatUserError(e, s));
    return null;
  }
  if (!context.mounted) return null;
  String? groupName;
  if (groupId != null) {
    for (final g in app.groups) {
      if (g.id == groupId) {
        groupName = g.name;
        break;
      }
    }
  }
  final picked = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    groupName == null
                        ? s.topicLabel
                        : '${s.topicLabel} · $groupName',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  if (groupName != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      s.tr3(
                        'Показаны только темы группы «$groupName»',
                        'Танҳо мавзӯъҳои гурӯҳи «$groupName» нишон дода мешаванд',
                        'Showing topics only for "$groupName"',
                      ),
                      style: TextStyle(
                          fontSize: 12, color: ctx.inkSubtle),
                    ),
                  ],
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add_circle_outline),
              title: Text(s.addTopic),
              onTap: () => Navigator.pop(ctx, true),
            ),
            if (topics.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Text(
                  s.tr3(
                    'В этой группе пока нет тем — создайте первую',
                    'Дар ин гурӯҳ мавзӯъ нест — аввалинро созед',
                    'No topics in this group yet — create one',
                  ),
                  style: TextStyle(
                      fontSize: 13, color: ctx.inkSubtle),
                ),
              ),
            for (final t in topics)
              ListTile(
                leading: const Icon(Icons.topic_outlined),
                title: Text(t.title),
                subtitle: Text(t.groupName),
                onTap: () => Navigator.pop(ctx, t),
              ),
          ],
        ),
      ),
    ),
  );
  if (picked is Topic) return picked;
  if (picked == true && context.mounted) {
    return showTopicEditor(
      context,
      app,
      presetGroupId: groupId,
      lockGroup: groupId != null,
    );
  }
  return null;
}

/// Дата открытия («показать ученикам с»): выбор даты, время 09:00. null — отмена.
Future<DateTime?> pickOpenDate(BuildContext context, {DateTime? initial}) async {
  final now = DateTime.now();
  final d = await showDatePicker(
    context: context,
    initialDate: initial ?? now.add(const Duration(days: 1)),
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: DateTime(now.year + 2),
  );
  if (d == null) return null;
  return DateTime(d.year, d.month, d.day, 9);
}

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

/// Создание темы. Возвращает созданную тему либо null.
Future<Topic?> showTopicEditor(
  BuildContext context,
  AppState app, {
  int? presetGroupId,
  bool lockGroup = false,
}) {
  return showModalBottomSheet<Topic>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _TopicEditor(
      app: app,
      presetGroupId: presetGroupId,
      lockGroup: lockGroup,
    ),
  );
}

class _TopicEditor extends StatefulWidget {
  const _TopicEditor({
    required this.app,
    this.presetGroupId,
    this.lockGroup = false,
  });
  final AppState app;
  final int? presetGroupId;
  final bool lockGroup;

  @override
  State<_TopicEditor> createState() => _TopicEditorState();
}

class _TopicEditorState extends State<_TopicEditor> {
  final _title = TextEditingController();
  int? _groupId;
  String? _lessonDate; // YYYY-MM-DD
  int? _lessonId;
  bool _sequential = false;
  bool _saving = false;
  String? _titleError;

  @override
  void initState() {
    super.initState();
    final groups = widget.app.groups;
    _groupId = widget.presetGroupId ?? (groups.isEmpty ? null : groups.first.id);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    if (_title.text.trim().isEmpty) {
      setState(() => _titleError = s.fieldRequired);
      return;
    }
    if (_groupId == null) return;
    setState(() {
      _saving = true;
      _titleError = null;
    });
    try {
      final t = await widget.app.materials.createTopic(
        groupId: _groupId!,
        title: _title.text,
        lessonDate: _lessonDate,
        lessonId: _lessonId,
        sequentialUnlock: _sequential,
      );
      if (mounted) Navigator.pop(context, t);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack(context, formatUserError(e, s));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final groups = widget.app.groups;
    final lessons = [
      for (final sl in widget.app.slots)
        if (sl.groupId == _groupId) sl,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.addTopic,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: InputDecoration(
                  labelText: s.topicTitleLabel, errorText: _titleError),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _groupId,
              isExpanded: true,
              decoration: InputDecoration(labelText: s.topicGroupLabel),
              items: [
                for (final g in groups)
                  DropdownMenuItem(value: g.id, child: Text(g.name)),
              ],
              onChanged: widget.lockGroup
                  ? null
                  : (v) => setState(() {
                        _groupId = v;
                        _lessonDate = null;
                        _lessonId = null;
                      }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _lessonDate,
              isExpanded: true,
              decoration: InputDecoration(labelText: s.topicLessonLabel),
              items: [
                DropdownMenuItem<String?>(
                    value: null, child: Text(s.noLessonLink)),
                for (final sl in lessons)
                  DropdownMenuItem<String?>(
                      value: sl.date,
                      child: Text('${sl.date} · ${sl.startTime}')),
              ],
              onChanged: (v) => setState(() {
                _lessonDate = v;
                LessonSlot? slot;
                for (final sl in lessons) {
                  if (sl.date == v) slot = sl;
                }
                _lessonId = slot?.lessonId;
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.sequentialLabel),
              subtitle: Text(s.sequentialHint),
              value: _sequential,
              onChanged: (v) => setState(() => _sequential = v),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(s.save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Создание или правка материала (pdf, видео-ссылка, презентация, ссылка, аудио).
/// Возвращает сохранённый элемент либо null.
Future<ContentItem?> showMaterialEditor(
  BuildContext context,
  AppState app, {
  required Topic topic,
  ContentItem? existing,
}) {
  return showModalBottomSheet<ContentItem>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MaterialEditor(app: app, topic: topic, existing: existing),
  );
}

class _MaterialEditor extends StatefulWidget {
  const _MaterialEditor(
      {required this.app, required this.topic, this.existing});
  final AppState app;
  final Topic topic;
  final ContentItem? existing;

  @override
  State<_MaterialEditor> createState() => _MaterialEditorState();
}

class _MaterialEditorState extends State<_MaterialEditor> {
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _url = TextEditingController(text: widget.existing?.url ?? '');
  late MaterialFormat _format = widget.existing?.format ?? MaterialFormat.pdf;
  bool _saving = false;
  String? _titleError;
  String? _urlError;

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _save({required bool publish}) async {
    final s = L10n.of(context);
    setState(() {
      _titleError = _title.text.trim().isEmpty ? s.fieldRequired : null;
      _urlError = _format != MaterialFormat.note && _url.text.trim().isEmpty
          ? s.fieldRequired
          : null;
    });
    if (_titleError != null || _urlError != null) return;
    setState(() => _saving = true);
    try {
      final base = widget.existing ??
          ContentItem(
              id: 0,
              topicId: widget.topic.id,
              kind: ContentKind.material,
              title: '');
      final saved = await widget.app.materials.saveItem(base.copyWith(
        title: _title.text,
        format: _format,
        url: _url.text.trim(),
        status: publish ? PublishStatus.published : base.status,
      ));
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack(context, formatUserError(e, s));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.existing == null ? s.newMaterialTitle : s.actionEdit,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text('${s.topicLabel}: ${widget.topic.title} · ${widget.topic.groupName}',
                style: TextStyle(
                    fontSize: 12, color: context.inkSubtle)),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: InputDecoration(
                  labelText: s.titleLabel, errorText: _titleError),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final f in MaterialFormat.values)
                  ChoiceChip(
                    label: Text(s.formatLabel(f.name)),
                    selected: _format == f,
                    onSelected: (_) => setState(() => _format = f),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_format != MaterialFormat.note)
              TextField(
                controller: _url,
                decoration: InputDecoration(
                    labelText: s.materialUrlLabel, errorText: _urlError),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => _save(publish: false),
                    child: Text(s.saveDraft),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : () => _save(publish: true),
                    child: Text(s.publishNow),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Выбор теста из моих курсов или создание нового (редактор открывается на весь экран).
/// Возвращает созданный элемент-тест либо null.
Future<ContentItem?> addQuizToTopic(
  BuildContext context,
  AppState app,
  Topic topic,
) async {
  final s = L10n.of(context);
  while (true) {
    List<Course> courses;
    try {
      courses = await app.listMyCourses();
    } catch (e) {
      if (context.mounted) _snack(context, formatUserError(e, s));
      return null;
    }
    if (!context.mounted) return null;
    final tests = [
      for (final c in courses)
        for (final t in c.tests) (c, t),
    ];
    final choice = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${s.pickQuizTitle} · ${topic.groupName}',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      s.tr3(
                        'Тест будет привязан к группе «${topic.groupName}» и недоступен другим группам.',
                        'Санҷиш ба гурӯҳи «${topic.groupName}» вобаста мешавад.',
                        'Quiz will be bound to "${topic.groupName}" only.',
                      ),
                      style: TextStyle(
                          fontSize: 12, color: ctx.inkSubtle),
                    ),
                  ],
                ),
              ),
              if (courses.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.add_circle_outline),
                  title: Text(s.createNewQuiz),
                  onTap: () => Navigator.pop(ctx, true),
                ),
              if (tests.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(s.noQuizzesYet),
                ),
              for (final (c, t) in tests)
                ListTile(
                  leading: const Icon(Icons.quiz_outlined),
                  title: Text(t.title),
                  subtitle: Text(c.title),
                  onTap: () => Navigator.pop(ctx, t),
                ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return null;
    if (choice is CourseTest) {
      try {
        return await app.materials.saveItem(ContentItem(
          id: 0,
          topicId: topic.id,
          kind: ContentKind.quiz,
          title: choice.title,
          quizId: choice.id,
          quizTitle: choice.title,
        ));
      } catch (e) {
        if (context.mounted) _snack(context, formatUserError(e, s));
        return null;
      }
    }
    if (choice == true) {
      // Новый тест создаётся в курсе: берём первый личный курс (выбор курса — в «Мои курсы»).
      final personal = courses.where((c) => c.isPersonal).toList();
      final course = personal.isEmpty ? courses.first : personal.first;
      await pushFullScreen<bool>(
        context,
        (_) => QuizBuilderScreen(appState: app, course: course),
      );
      continue; // перечитать тесты и снова показать выбор
    }
    return null;
  }
}

/// Показывает ошибку «недоступно на сервере» мягко: тот же формат, что и везде.
bool isNotAvailable(Object e) => e is ApiException && e.isNotAvailable;
