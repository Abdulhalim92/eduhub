import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/design/paginator.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/material_content_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'assignment_detail_screen.dart';
import 'assignment_editor_screen.dart';
import 'lesson_path_screen.dart';
import 'material_detail_screen.dart';
import 'material_edit_screen.dart';
import 'materials_dialogs.dart';
import 'materials_item_tile.dart';
import 'my_courses_screen.dart';
import 'student_preview_screen.dart';

/// Вкладка «Материалы»: курс/группа → тема (занятие) → материалы, задания, тесты.
/// Режимы «По группам», «По урокам», «Все», поиск, фильтры по типу/статусу/группе,
/// постраничная навигация по 10 ([Paginator]), pull-to-refresh, пустое и ошибочное состояния.
/// «Мои курсы» и передача курса в центр доступны карточкой вверху списка.
class MaterialsScreen extends StatefulWidget {
  const MaterialsScreen(
      {super.key, required this.appState, this.pageSize = kPageSize});

  final AppState appState;
  final int pageSize;

  @override
  State<MaterialsScreen> createState() => _MaterialsScreenState();
}

class _MaterialsScreenState extends State<MaterialsScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;
  ContentQuery _query = const ContentQuery();
  final List<ContentEntry> _entries = [];
  final Map<int, ItemProgress> _progress = {};
  int _total = 0;
  int _page = 1;
  int _wanted = 1;
  bool _loading = true;
  bool _pageLoading = false;
  bool _notAvailable = false;
  Object? _error;
  bool _pageFailed = false;
  int _gen = 0;

  AppState get _app => widget.appState;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  /// Загружает страницу [page] (по умолчанию первую); [keepPages] — перечитать текущую
  /// после правки, чтобы список не «прыгал». Прежняя страница остаётся на экране,
  /// пока идёт запрос; при ошибке она же остаётся, а у пагинатора появляется «Повторить».
  Future<void> _reload({bool keepPages = false, int? page}) async {
    final target = page ?? (keepPages ? _page : 1);
    final gen = ++_gen;
    _wanted = target;
    setState(() {
      _loading = _entries.isEmpty;
      _pageLoading = _entries.isNotEmpty;
      _error = null;
      _pageFailed = false;
    });
    try {
      var p = await _app.materials
          .page(_query, page: target, pageSize: widget.pageSize);
      if (!mounted || gen != _gen) return;
      final last = pageCount(p.total, widget.pageSize);
      if (p.entries.isEmpty && p.total > 0 && target > last) {
        // Страница опустела (после правки): показываем последнюю.
        p = await _app.materials
            .page(_query, page: last, pageSize: widget.pageSize);
        if (!mounted || gen != _gen) return;
      }
      setState(() {
        _notAvailable = false;
        _entries
          ..clear()
          ..addAll(p.entries);
        _progress
          ..clear()
          ..addAll(p.progress);
        _total = p.total;
        _page = clampPage(target, pageCount(p.total, widget.pageSize));
      });
      if (page != null && _scroll.hasClients) _scroll.jumpTo(0);
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        if (e is ApiException && e.isNotAvailable) {
          _notAvailable = true;
        } else if (_entries.isEmpty) {
          _error = e;
        } else {
          _pageFailed = true;
        }
      });
    } finally {
      if (mounted && gen == _gen) {
        setState(() {
          _loading = false;
          _pageLoading = false;
        });
      }
    }
  }

  void _setQuery(ContentQuery q) {
    _query = q;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _reload(); // смена фильтра, поиска или режима: страница 1
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _setQuery(_query.copyWith(search: v));
    });
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<T?> _guard<T>(Future<T> Function() op) async {
    final s = L10n.of(context);
    try {
      return await op();
    } catch (e) {
      if (mounted) _snack(formatUserError(e, s));
      return null;
    }
  }

  // --- создание ---

  bool get _kindNeedsGroup =>
      _query.kind == ContentKind.assignment ||
      _query.kind == ContentKind.quiz;

  Future<void> _add() async {
    final s = L10n.of(context);
    final kind = _query.kind;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('add-topic'),
              leading: const Icon(Icons.topic_outlined),
              title: Text(s.addTopic),
              onTap: () => Navigator.pop(ctx, 'topic'),
            ),
            if (kind == null || kind == ContentKind.material)
              ListTile(
                key: const Key('add-material'),
                leading: const Icon(Icons.description_outlined),
                title: Text(s.addMaterialItem),
                onTap: () => Navigator.pop(ctx, 'material'),
              ),
            if (kind == null || kind == ContentKind.assignment)
              ListTile(
                key: const Key('add-assignment'),
                leading: const Icon(Icons.assignment_outlined),
                title: Text(s.addAssignment),
                onTap: () => Navigator.pop(ctx, 'assignment'),
              ),
            if (kind == null || kind == ContentKind.quiz)
              ListTile(
                key: const Key('add-quiz'),
                leading: const Icon(Icons.quiz_outlined),
                title: Text(s.addQuiz),
                onTap: () => Navigator.pop(ctx, 'quiz'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'topic') {
      await _addTopic();
      return;
    }
    var targetGroupId = _query.groupId;
    if (targetGroupId == null &&
        (choice == 'assignment' || choice == 'quiz') &&
        _kindNeedsGroup &&
        _app.groups.isNotEmpty) {
      if (_app.groups.length == 1) {
        targetGroupId = _app.groups.first.id;
      } else {
        final pickedGroup = await pickGroup(context, _app.groups);
        if (pickedGroup == null || !mounted) return;
        targetGroupId = pickedGroup.id;
        _setQuery(_query.copyWith(groupId: targetGroupId));
      }
    }
    final topic = await pickTopic(context, _app, groupId: targetGroupId);
    if (topic == null || !mounted) return;
    ContentItem? saved;
    switch (choice) {
      case 'material':
        saved = await showMaterialEditor(context, _app, topic: topic);
      case 'assignment':
        saved = await pushFullScreen<ContentItem>(context,
            (_) => AssignmentEditorScreen(appState: _app, topic: topic));
      default:
        saved = await addQuizToTopic(context, _app, topic);
    }
    if (saved != null && mounted) {
      _snack(s.itemSaved);
      _reload();
    }
  }

  Future<void> _addTopic() async {
    final s = L10n.of(context);
    final t = await showTopicEditor(
      context,
      _app,
      presetGroupId: _query.groupId,
      lockGroup: _kindNeedsGroup && _query.groupId != null,
    );
    if (t != null && mounted) {
      _snack(s.topicCreated);
      _reload();
    }
  }

  // --- действия над элементом ---

  Future<void> _onAction(ContentEntry e, ItemAction a) async {
    final s = L10n.of(context);
    final item = e.item;
    switch (a) {
      case ItemAction.open:
        if (item.kind == ContentKind.assignment) {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => AssignmentDetailScreen(
              appState: _app,
              item: item,
              topic: e.topic,
              progress: _progress[item.id] ?? ItemProgress.zero,
            ),
          ));
          if (mounted) _reload(keepPages: true);
        } else if (item.kind == ContentKind.material) {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) =>
                MaterialDetailScreen(appState: _app, itemId: item.id),
          ));
          if (mounted) _reload(keepPages: true);
        } else {
          _showInfo(e);
        }
      case ItemAction.edit:
        ContentItem? saved;
        if (item.kind == ContentKind.assignment) {
          saved = await pushFullScreen<ContentItem>(
              context,
              (_) => AssignmentEditorScreen(
                  appState: _app, topic: e.topic, existing: item));
        } else if (item.kind == ContentKind.material) {
          final d = await _guard(() => _app.materials.detail(item.id));
          if (d == null || !mounted) return;
          final v = await pushFullScreen<MaterialVersion>(
              context, (_) => MaterialEditScreen(appState: _app, detail: d));
          if (v != null) saved = item;
        }
        if (saved != null && mounted) _reload(keepPages: true);
      case ItemAction.duplicate:
        final c =
            await _guard(() => _app.materials.duplicate(item.id, s.copySuffix));
        if (c != null && mounted) {
          _snack(s.itemDuplicated);
          _reload(keepPages: true);
        }
      case ItemAction.copyTopic:
        final g = await pickGroup(context, _app.groups,
            excludeGroupId: e.topic.groupId);
        if (g == null || !mounted) return;
        final t = await _guard(
            () => _app.materials.copyTopicToGroup(e.topic.id, g.id));
        if (t != null && mounted) {
          _snack(s.topicCopied(g.name));
          _reload(keepPages: true);
        }
      case ItemAction.preview:
        await _preview(e.topic.id);
      case ItemAction.publish:
        await _status(item, PublishStatus.published);
      case ItemAction.toDraft:
        await _status(item, PublishStatus.draft);
      case ItemAction.archive:
        await _status(item, PublishStatus.archived);
      case ItemAction.scheduleOpen:
        final d = await pickOpenDate(context, initial: item.openAt);
        if (d == null || !mounted) return;
        await _status(item, PublishStatus.published, openAt: d);
    }
  }

  Future<void> _status(ContentItem item, PublishStatus st,
      {DateTime? openAt}) async {
    final r = await _guard(
        () => _app.materials.setStatus(item.id, st, openAt: openAt));
    if (r != null && mounted) _reload(keepPages: true);
  }

  Future<void> _preview(int topicId) async {
    final topics = await _guard(() => _app.materials.topics());
    if (topics == null || !mounted) return;
    final matches = topics.where((t) => t.id == topicId);
    if (matches.isEmpty) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => StudentPreviewScreen(topic: matches.first)));
  }

  void _showInfo(ContentEntry e) {
    final s = L10n.of(context);
    final p = _progress[e.item.id];
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.item.title,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('${e.topic.title} · ${e.topic.groupName}',
                  style: TextStyle(color: ctx.inkSubtle)),
              if (e.item.kind == ContentKind.quiz ||
                  e.item.kind == ContentKind.assignment) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: ctx.infoBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lock_outline, size: 16, color: ctx.infoFg),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.tr3(
                            'Привязано к группе «${e.topic.groupName}» — недоступно другим группам',
                            'Ба гурӯҳи «${e.topic.groupName}» вобаста аст',
                            'Bound to "${e.topic.groupName}" — isolated from other groups',
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: ctx.infoFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (e.item.kind == ContentKind.material && e.item.url.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(e.item.url),
                ),
              if (p != null && p.total > 0) ...[
                const SizedBox(height: 12),
                ProgressSummary(
                    progress: p,
                    showSubmission: e.item.kind != ContentKind.material),
              ],
              const SizedBox(height: 8),
              Text(s.publishStatusLabel(e.item.status.name)),
            ],
          ),
        ),
      ),
    );
  }

  // --- построение ---

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        key: const Key('materials-add'),
        tooltip: s.addMaterialItem,
        onPressed: _add,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          _controls(s),
          PageLoadingBar(active: _pageLoading),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _reload(),
              child: _list(s),
            ),
          ),
        ],
      ),
    );
  }

  Widget _controls(AppStrings s) {
    final groups = _app.groups;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _sectionChip(s, null, s.tr3('Все типы', 'Ҳама', 'All types'),
                      Icons.apps_outlined),
                  const SizedBox(width: 8),
                  _sectionChip(s, ContentKind.material,
                      s.kindLabel(ContentKind.material),
                      Icons.folder_copy_outlined),
                  const SizedBox(width: 8),
                  _sectionChip(s, ContentKind.assignment,
                      s.kindLabel(ContentKind.assignment),
                      Icons.assignment_outlined),
                  const SizedBox(width: 8),
                  _sectionChip(s, ContentKind.quiz,
                      s.kindLabel(ContentKind.quiz), Icons.quiz_outlined),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ContentView>(
              segments: [
                ButtonSegment(
                    value: ContentView.byGroup, label: Text(s.viewByGroup)),
                ButtonSegment(
                    value: ContentView.byLesson, label: Text(s.viewByLesson)),
                ButtonSegment(value: ContentView.all, label: Text(s.viewAll)),
              ],
              selected: {_query.view},
              showSelectedIcon: false,
              onSelectionChanged: (v) =>
                  _setQuery(_query.copyWith(view: v.first)),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _search,
            onChanged: _onSearch,
            decoration: InputDecoration(
              hintText: s.contentSearchHint,
              prefixIcon: const Icon(Icons.search),
              isDense: true,
            ),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    PopupMenuButton<PublishStatus?>(
                      key: const Key('status-filter'),
                      onSelected: (v) => _setQuery(v == null
                          ? _query.copyWith(clearStatus: true)
                          : _query.copyWith(status: v)),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: null, child: Text(s.all)),
                        for (final st in PublishStatus.values)
                          PopupMenuItem(
                              value: st,
                              child: Text(s.publishStatusLabel(st.name))),
                      ],
                      child: Chip(
                        avatar: const Icon(Icons.flag_outlined, size: 16),
                        label: Text(_query.status == null
                            ? s.statusFilterLabel
                            : s.publishStatusLabel(_query.status!.name)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (groups.length > 1)
                      PopupMenuButton<int?>(
                        key: const Key('group-filter'),
                        onSelected: (v) => _setQuery(v == null
                            ? _query.copyWith(clearGroup: true)
                            : _query.copyWith(groupId: v)),
                        itemBuilder: (_) => [
                          PopupMenuItem(value: null, child: Text(s.all)),
                          for (final g in groups)
                            PopupMenuItem(value: g.id, child: Text(g.name)),
                        ],
                        child: Chip(
                          avatar: const Icon(Icons.groups_outlined, size: 16),
                          label: Text(_query.groupId == null
                              ? s.groupFilterLabel
                              : groups
                                  .firstWhere((g) => g.id == _query.groupId,
                                      orElse: () => groups.first)
                                  .name),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_query.hasFilters)
              TextButton(
                onPressed: () {
                  _search.clear();
                  _setQuery(ContentQuery(view: _query.view));
                },
                child: Text(s.resetFilters),
              ),
          ]),
        ],
      ),
    );
  }

  /// Плоский список «заголовок группы/занятия → заголовок темы → элемент».
  List<Widget> _rows(AppStrings s) {
    final out = <Widget>[];
    String? lastSection;
    int? lastTopic;
    for (final e in _entries) {
      final t = e.topic;
      final section = switch (_query.view) {
        ContentView.byGroup => t.groupName,
        ContentView.byLesson =>
          t.lessonDate == null ? s.freeTopic : s.lessonOn(t.lessonDate!),
        ContentView.all => null,
      };
      if (section != null && section != lastSection) {
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
          child: Text(section,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        ));
        lastSection = section;
        lastTopic = null;
      }
      if (_query.view != ContentView.all && t.id != lastTopic) {
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
          child: Text(
            _query.view == ContentView.byLesson
                ? '${t.title} · ${t.groupName}'
                : (t.lessonDate == null
                    ? '${t.title} · ${s.freeTopic}'
                    : '${t.title} · ${s.lessonOn(t.lessonDate!)}'),
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.inkSubtle),
          ),
        ));
        lastTopic = t.id;
      }
      out.add(ContentItemTile(
        key: ValueKey('item-${e.item.id}'),
        entry: e,
        progress: _progress[e.item.id],
        showTopic: _query.view == ContentView.all,
        onAction: (a) => _onAction(e, a),
      ));
    }
    return out;
  }

  Widget _sectionChip(
      AppStrings s, ContentKind? kind, String label, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    final selected = _query.kind == kind;
    return ChoiceChip(
      key: ValueKey('section-${kind?.name ?? 'all'}'),
      avatar: Icon(icon,
          size: 16, color: selected ? cs.onPrimary : context.inkSubtle),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: cs.primary,
      backgroundColor: cs.surface,
      labelStyle: TextStyle(
        color: selected ? cs.onPrimary : context.ink,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: (_) => _setQuery(kind == null
          ? _query.copyWith(clearKind: true)
          : _query.copyWith(kind: kind)),
    );
  }

  Widget _groupPickPrompt(AppStrings s) {
    final groups = _app.groups;
    final kindLabel = s.kindLabel(_query.kind!);
    return Card(
      key: const Key('group-pick-prompt'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.groups_outlined, color: context.infoFg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    s.tr3(
                      'Выберите группу, чтобы видеть её «$kindLabel»',
                      'Гурӯҳро интихоб кунед',
                      'Pick a group to see its "$kindLabel"',
                    ),
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              s.tr3(
                'ДЗ и тесты привязаны к группе и не видны другим группам.',
                'Вазифа ва санҷишҳо ба гурӯҳ вобастаанд.',
                'Homework and tests are bound to a group and not shared.',
              ),
              style: TextStyle(fontSize: 12, color: context.inkSubtle),
            ),
            const SizedBox(height: 10),
            if (groups.isEmpty)
              Text(s.tr3('Групп нет', 'Гурӯҳ нест', 'No groups'),
                  style: TextStyle(color: context.inkSubtle))
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in groups)
                    ActionChip(
                      key: ValueKey('pick-group-${g.id}'),
                      avatar: const Icon(Icons.arrow_forward, size: 16),
                      label: Text(g.name),
                      onPressed: () =>
                          _setQuery(_query.copyWith(groupId: g.id)),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _activeGroupBanner(AppStrings s) {
    final groups = _app.groups;
    final matched = groups.where((g) => g.id == _query.groupId);
    if (matched.isEmpty) return const SizedBox.shrink();
    final group = matched.first;
    final kindLabel = s.kindLabel(_query.kind!);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        key: const Key('active-group-banner'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: context.infoBg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(
              Icons.groups_outlined,
              size: 18,
              color: context.infoFg,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.tr3(
                  '$kindLabel группы: ${group.name}',
                  '$kindLabel гурӯҳ: ${group.name}',
                  '$kindLabel for ${group.name}',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: context.infoFg,
                ),
              ),
            ),
            if (groups.length > 1)
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () async {
                  final next = await pickGroup(context, groups,
                      excludeGroupId: group.id);
                  if (next != null && mounted) {
                    _setQuery(_query.copyWith(groupId: next.id));
                  }
                },
                child: Text(
                  s.tr3('Сменить', 'Иваз', 'Switch'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _list(AppStrings s) {
    final kindNeedsGroup = _kindNeedsGroup;
    final header = <Widget>[
      MyCoursesEntryCard(appState: _app),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('add-topic-inline'),
              onPressed: _addTopic,
              icon: const Icon(Icons.topic_outlined, size: 18),
              label: Text(
                s.addTopic,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('teacher-lesson-path-btn'),
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TeacherLessonPathScreen(
                      appState: _app,
                      initialGroupId: _query.groupId,
                    ),
                  ),
                );
                if (mounted) _reload(keepPages: true);
              },
              icon: const Icon(Icons.route_rounded, size: 18),
              label: Text(
                s.teacherCoursePathBtn,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
      if (kindNeedsGroup && _query.groupId != null) _activeGroupBanner(s),
    ];
    // ДЗ и тесты строго по группе: без выбранной группы — просим выбрать.
    if (kindNeedsGroup && _query.groupId == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [...header, const SizedBox(height: 8), _groupPickPrompt(s)],
      );
    }
    if (_loading && _entries.isEmpty) {
      return ListView(children: const [
        Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator())),
      ]);
    }
    if (_notAvailable) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          ...header,
          EmptyStateIllustration(
              title: s.tabMaterials, subtitle: s.featureNotAvailable),
        ],
      );
    }
    if (_error != null && _entries.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          ...header,
          Text(formatUserError(_error!, s),
              key: const Key('materialsError'),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.dangerFg)),
          Center(
              child:
                  TextButton(onPressed: () => _reload(), child: Text(s.retry))),
        ],
      );
    }
    if (_entries.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          ...header,
          EmptyStateIllustration(
              title: s.contentEmpty, subtitle: s.contentEmptyHint),
        ],
      );
    }
    final rows = _rows(s);
    return ListView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      children: [
        ...header,
        ...rows,
        Paginator(
          page: _page,
          total: _total,
          pageSize: widget.pageSize,
          loading: _pageLoading,
          failed: _pageFailed,
          onRetry: () => _reload(page: _wanted),
          onPageChanged: (p) => _reload(page: p),
        ),
      ],
    );
  }
}
