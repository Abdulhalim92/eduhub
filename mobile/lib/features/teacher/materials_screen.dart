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
import 'center_switcher.dart';
import 'lesson_path_screen.dart';
import 'material_detail_screen.dart';
import 'material_edit_screen.dart';
import 'materials_dialogs.dart';
import 'materials_item_tile.dart';
import 'my_courses_screen.dart';
import 'student_preview_screen.dart';

enum _TopicAction { add, copyToGroup, preview }

/// Вкладка «Материалы» с двумя пространствами:
/// 1) «Занятия групп»: контекст группы сверху, поиск/фильтры, аккордеоны тем с быстрыми действиями.
/// 2) «Библиотека курсов»: «Мои курсы» и «Каталог центра» на одном экране без вложенных вкладок.
class MaterialsScreen extends StatefulWidget {
  const MaterialsScreen({
    super.key,
    required this.appState,
    this.pageSize = kPageSize,
  });

  final AppState appState;
  final int pageSize;

  @override
  State<MaterialsScreen> createState() => _MaterialsScreenState();
}

class _MaterialsScreenState extends State<MaterialsScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _libraryReload = ValueNotifier<int>(0);
  Timer? _debounce;

  bool _showLibrary = false;
  int? _lastGroupId;
  final Set<int> _collapsedTopics = {};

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
    final focus = _app.takeMaterialsFocusGroup();
    if (focus != null) {
      _lastGroupId = focus;
      _query = _query.copyWith(groupId: focus);
    }
    _app.addListener(_onAppChanged);
    _reload();
  }

  /// Переход из карточки группы: открыть «Занятия групп» и выбрать нужную группу.
  void _onAppChanged() {
    final focus = _app.takeMaterialsFocusGroup();
    if (focus != null && mounted) {
      _lastGroupId = focus;
      if (_showLibrary) {
        setState(() => _showLibrary = false);
      }
      _setQuery(_query.copyWith(groupId: focus));
    }
  }

  @override
  void dispose() {
    _app.removeListener(_onAppChanged);
    _debounce?.cancel();
    _libraryReload.dispose();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  /// Загружает страницу [page] (по умолчанию первую); [keepPages] — перечитать текущую
  /// после правки, чтобы список не «прыгал».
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
    if (q.groupId != null) {
      _lastGroupId = q.groupId;
    }
    _query = q;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _reload();
  }

  /// Переключает тип контента; для «ДЗ» и «Тесты» автоматически подставляет
  /// последнюю выбранную группу или первую активную, чтобы избежать экрана-заглушки.
  void _selectKind(ContentKind? kind) {
    if (kind == null) {
      _setQuery(_query.copyWith(clearKind: true));
      return;
    }
    final needsGroup =
        kind == ContentKind.assignment || kind == ContentKind.quiz;
    int? resolvedGroupId = _query.groupId;
    if (needsGroup && resolvedGroupId == null && _app.groups.isNotEmpty) {
      final hasLast =
          _lastGroupId != null && _app.groups.any((g) => g.id == _lastGroupId);
      resolvedGroupId = hasLast ? _lastGroupId : _app.groups.first.id;
      _lastGroupId = resolvedGroupId;
    }
    _setQuery(_query.copyWith(kind: kind, groupId: resolvedGroupId));
  }

  void _selectGroup(int? groupId) {
    if (groupId == null) {
      // «Все группы»: если были открыты ДЗ/Тесты, сбрасываем тип на «Все»,
      // так как ДЗ и тесты всегда привязаны к конкретной группе.
      final clearKind = _kindNeedsGroup;
      _setQuery(_query.copyWith(clearGroup: true, clearKind: clearKind));
    } else {
      _lastGroupId = groupId;
      _setQuery(_query.copyWith(groupId: groupId));
    }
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

  bool get _kindNeedsGroup =>
      _query.kind == ContentKind.assignment || _query.kind == ContentKind.quiz;

  // --- создание ---

  Future<void> _add({Topic? presetTopic}) async {
    final s = L10n.of(context);
    final kind = presetTopic == null ? _query.kind : null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (presetTopic != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Icon(Icons.topic_outlined, size: 18, color: ctx.infoFg),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        presetTopic.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: ctx.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (presetTopic == null)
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
    var topic = presetTopic;
    if (topic == null) {
      topic = await pickTopic(context, _app, groupId: _query.groupId);
      if (topic == null || !mounted) return;
    }
    ContentItem? saved;
    switch (choice) {
      case 'material':
        saved = await showMaterialEditor(context, _app, topic: topic);
      case 'assignment':
        saved = await pushFullScreen<ContentItem>(
          context,
          (_) => AssignmentEditorScreen(appState: _app, topic: topic!),
        );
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

  Future<void> _createCourse() async {
    final created = await showCreateCourseSheet(context, _app);
    if (created != null && mounted) {
      _libraryReload.value++;
    }
  }

  // --- действия над темой ---

  Future<void> _onTopicAction(Topic t, _TopicAction action) async {
    final s = L10n.of(context);
    switch (action) {
      case _TopicAction.add:
        await _add(presetTopic: t);
      case _TopicAction.copyToGroup:
        final g =
            await pickGroup(context, _app.groups, excludeGroupId: t.groupId);
        if (g == null || !mounted) return;
        final copied = await _guard(
            () => _app.materials.copyTopicToGroup(t.id, g.id));
        if (copied != null && mounted) {
          _snack(s.topicCopied(g.name));
          _reload(keepPages: true);
        }
      case _TopicAction.preview:
        await _preview(t.id);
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
        await _onTopicAction(e.topic, _TopicAction.copyToGroup);
      case ItemAction.preview:
        await _onTopicAction(e.topic, _TopicAction.preview);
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
      useRootNavigator: true,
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
      floatingActionButton: _showLibrary
          ? FloatingActionButton.extended(
              key: const Key('materials-add-course'),
              onPressed: _createCourse,
              icon: const Icon(Icons.add),
              label: Text(s.createCourse),
            )
          : FloatingActionButton.extended(
              key: const Key('materials-add'),
              onPressed: () => _add(),
              icon: const Icon(Icons.add),
              label: Text(s.tr3('Создать', 'Сохтан', 'Create')),
            ),
      body: Column(
        children: [
          _topHeader(s),
          if (!_showLibrary) PageLoadingBar(active: _pageLoading),
          Expanded(
            child: _showLibrary
                ? CourseLibraryView(
                    appState: _app,
                    onReloadSignal: _libraryReload,
                  )
                : RefreshIndicator(
                    onRefresh: () => _reload(),
                    child: _list(s),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _topHeader(AppStrings s) {
    final cs = Theme.of(context).colorScheme;
    final centers = _app.centersForRole('teacher');
    final groups = _app.groups;
    final statusActive = _query.status != null;
    final mediaActive = _query.media != null;
    final viewActive = _query.view != ContentView.byGroup;
    final filterCount =
        (statusActive ? 1 : 0) + (mediaActive ? 1 : 0) + (viewActive ? 1 : 0);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: context.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (centers.length > 1) ...[
              DropdownButtonFormField<int>(
                key: const Key('materialsCenter'),
                initialValue: _app.session?.tenantId,
                isExpanded: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.apartment_outlined, size: 20),
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                items: [
                  for (final c in centers)
                    DropdownMenuItem<int>(
                      value: c.tenantId,
                      child: Text(c.tenantName, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v != null && v != _app.session?.tenantId) {
                    switchCenterWithFeedback(context, _app, v);
                  }
                },
              ),
              const SizedBox(height: 8),
            ],
            _workspaceSwitcher(s),
            if (!_showLibrary) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    s.tr3('Рабочая группа', 'Гурӯҳи корӣ', 'Working group'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: context.inkSubtle,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    key: const Key('teacher-lesson-path-btn'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                    ),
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
                    icon: const Icon(Icons.route_rounded, size: 17),
                    label: Text(
                      s.teacherCoursePathBtn,
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _groupChip(
                      key: const Key('group-chip-all'),
                      label: s.tr3('Все группы', 'Ҳама гурӯҳҳо', 'All groups'),
                      selected: _query.groupId == null,
                      onTap: () => _selectGroup(null),
                    ),
                    for (final g in groups) ...[
                      const SizedBox(width: 6),
                      _groupChip(
                        key: ValueKey('group-chip-${g.id}'),
                        label: g.name,
                        selected: _query.groupId == g.id,
                        onTap: () => _selectGroup(g.id),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: (v) {
                        setState(() {});
                        _onSearch(v);
                      },
                      decoration: InputDecoration(
                        hintText: s.contentSearchHint,
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _search.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () {
                                  _search.clear();
                                  setState(() {});
                                  _setQuery(_query.copyWith(search: ''));
                                },
                              )
                            : null,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    key: const Key('materials-filters-btn'),
                    onPressed: () => _openFiltersSheet(s),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      minimumSize: const Size(0, 40),
                      backgroundColor: filterCount > 0 ? context.infoBg : null,
                      side: BorderSide(
                        color: filterCount > 0
                            ? cs.primary.withValues(alpha: 0.4)
                            : context.hairline,
                      ),
                    ),
                    icon: Icon(
                      Icons.tune,
                      size: 17,
                      color: filterCount > 0 ? context.infoFg : cs.onSurface,
                    ),
                    label: Text(
                      filterCount > 0
                          ? '${s.tr3('Фильтры', 'Филтрҳо', 'Filters')} ($filterCount)'
                          : s.tr3('Фильтры', 'Филтрҳо', 'Filters'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            filterCount > 0 ? FontWeight.w700 : FontWeight.w600,
                        color: filterCount > 0 ? context.infoFg : cs.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _sectionChip(s, null, s.tr3('Все', 'Ҳама', 'All'),
                        Icons.apps_outlined),
                    const SizedBox(width: 6),
                    _sectionChip(
                      s,
                      ContentKind.material,
                      s.kindLabel(ContentKind.material),
                      Icons.folder_copy_outlined,
                    ),
                    const SizedBox(width: 6),
                    _sectionChip(
                      s,
                      ContentKind.assignment,
                      s.kindLabel(ContentKind.assignment),
                      Icons.assignment_outlined,
                    ),
                    const SizedBox(width: 6),
                    _sectionChip(
                      s,
                      ContentKind.quiz,
                      s.kindLabel(ContentKind.quiz),
                      Icons.quiz_outlined,
                    ),
                  ],
                ),
              ),
              if (statusActive ||
                  mediaActive ||
                  viewActive ||
                  _query.kind != null ||
                  _query.search.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (viewActive)
                        InputChip(
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          backgroundColor: context.infoBg,
                          label: Text(
                            _query.view == ContentView.byLesson
                                ? s.viewByLesson
                                : s.viewAll,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: context.infoFg,
                            ),
                          ),
                          onDeleted: () => _setQuery(
                              _query.copyWith(view: ContentView.byGroup)),
                        ),
                      if (mediaActive)
                        InputChip(
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          backgroundColor: context.infoBg,
                          label: Text(
                            _query.media == MaterialMedia.video
                                ? s.mediaVideo
                                : s.mediaText,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: context.infoFg,
                            ),
                          ),
                          onDeleted: () =>
                              _setQuery(_query.copyWith(clearMedia: true)),
                        ),
                      if (statusActive)
                        InputChip(
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          backgroundColor: context.infoBg,
                          label: Text(
                            s.publishStatusLabel(_query.status!.name),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: context.infoFg,
                            ),
                          ),
                          onDeleted: () =>
                              _setQuery(_query.copyWith(clearStatus: true)),
                        ),
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () {
                          _search.clear();
                          _setQuery(const ContentQuery());
                        },
                        child: Text(s.resetFilters),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _workspaceSwitcher(AppStrings s) {
    final cs = Theme.of(context).colorScheme;
    Widget tab({
      required Key key,
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
            decoration: BoxDecoration(
              color: selected ? cs.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: cs.shadow.withValues(alpha: 0.06),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? cs.primary : context.inkSubtle,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.hairline.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          tab(
            key: const Key('materials-tab-groups'),
            label: s.tr3('Занятия групп', 'Дарсҳои гурӯҳҳо', 'Group lessons'),
            selected: !_showLibrary,
            onTap: () {
              if (_showLibrary) setState(() => _showLibrary = false);
            },
          ),
          tab(
            key: const Key('materials-tab-library'),
            label: s.tr3(
                'Библиотека курсов', 'Китобхонаи курсҳо', 'Course library'),
            selected: _showLibrary,
            onTap: () {
              if (!_showLibrary) setState(() => _showLibrary = true);
            },
          ),
        ],
      ),
    );
  }

  Widget _groupChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return ChoiceChip(
      key: key,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      showCheckmark: false,
      label: Text(label, style: const TextStyle(fontSize: 12.5)),
      selected: selected,
      selectedColor: cs.primary,
      backgroundColor: cs.surface,
      labelStyle: TextStyle(
        color: selected ? cs.onPrimary : context.ink,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
      ),
      onSelected: (_) => onTap(),
    );
  }

  Widget _sectionChip(
      AppStrings s, ContentKind? kind, String label, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    final selected = _query.kind == kind;
    return ChoiceChip(
      key: ValueKey('section-${kind?.name ?? 'all'}'),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      avatar: Icon(icon,
          size: 15, color: selected ? cs.onPrimary : context.inkSubtle),
      label: Text(label, style: const TextStyle(fontSize: 12.5)),
      selected: selected,
      showCheckmark: false,
      selectedColor: cs.primary,
      backgroundColor: cs.surface,
      labelStyle: TextStyle(
        color: selected ? cs.onPrimary : context.ink,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      onSelected: (_) => _selectKind(kind),
    );
  }

  void _openFiltersSheet(AppStrings s) {
    final cs = Theme.of(context).colorScheme;
    final hasExtraFilters = _query.status != null ||
        _query.media != null ||
        _query.view != ContentView.byGroup;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.tr3('Фильтры материалов', 'Филтрҳои мавод',
                          'Content filters'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  if (hasExtraFilters)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _setQuery(_query.copyWith(
                          view: ContentView.byGroup,
                          clearStatus: true,
                          clearMedia: true,
                        ));
                      },
                      child: Text(s.resetFilters),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                s.tr3('Группировка', 'Гурӯҳбандӣ', 'Grouping'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: ctx.inkSubtle,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    key: const Key('view-byGroup'),
                    label: Text(s.tr3('По темам', 'Аз рӯи мавзӯъ', 'By topics')),
                    selected: _query.view == ContentView.byGroup,
                    onSelected: (_) {
                      Navigator.pop(ctx);
                      _setQuery(_query.copyWith(view: ContentView.byGroup));
                    },
                  ),
                  ChoiceChip(
                    key: const Key('view-byLesson'),
                    label: Text(s.viewByLesson),
                    selected: _query.view == ContentView.byLesson,
                    onSelected: (_) {
                      Navigator.pop(ctx);
                      _setQuery(_query.copyWith(view: ContentView.byLesson));
                    },
                  ),
                  ChoiceChip(
                    key: const Key('view-all'),
                    label: Text(s.tr3('Списком', 'Рӯйхат', 'Flat list')),
                    selected: _query.view == ContentView.all,
                    onSelected: (_) {
                      Navigator.pop(ctx);
                      _setQuery(_query.copyWith(view: ContentView.all));
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                s.tr3('Формат материалов', 'Шакли мавод', 'Material format'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: ctx.inkSubtle,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final m in <MaterialMedia?>[
                    null,
                    MaterialMedia.text,
                    MaterialMedia.video,
                  ])
                    ChoiceChip(
                      key: ValueKey('media-${m?.name ?? 'all'}'),
                      label: Text(
                        switch (m) {
                          null => s.mediaAll,
                          MaterialMedia.text => s.mediaText,
                          MaterialMedia.video => s.mediaVideo,
                        },
                      ),
                      selected: _query.media == m,
                      onSelected: (_) {
                        Navigator.pop(ctx);
                        if (m == null) {
                          _setQuery(_query.copyWith(clearMedia: true));
                        } else {
                          _setQuery(_query.copyWith(
                            kind: ContentKind.material,
                            media: m,
                          ));
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                s.statusFilterLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: ctx.inkSubtle,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(s.all),
                    selected: _query.status == null,
                    onSelected: (_) {
                      Navigator.pop(ctx);
                      _setQuery(_query.copyWith(clearStatus: true));
                    },
                  ),
                  for (final st in PublishStatus.values)
                    ChoiceChip(
                      label: Text(s.publishStatusLabel(st.name)),
                      selected: _query.status == st,
                      onSelected: (_) {
                        Navigator.pop(ctx);
                        _setQuery(_query.copyWith(status: st));
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Аккордеоны тем (в режимах `byGroup` и `byLesson`) или плоский список (`all`).
  List<Widget> _rows(AppStrings s) {
    if (_query.view == ContentView.all) {
      return [
        for (final e in _entries)
          ContentItemTile(
            key: ValueKey('item-${e.item.id}'),
            entry: e,
            progress: _progress[e.item.id],
            showTopic: true,
            hideGroupBadge: _query.groupId != null,
            onAction: (a) => _onAction(e, a),
          ),
      ];
    }

    final grouped = <int, List<ContentEntry>>{};
    for (final e in _entries) {
      grouped.putIfAbsent(e.topic.id, () => []).add(e);
    }

    return [
      for (final groupEntries in grouped.values)
        _TopicAccordionCard(
          key: ValueKey('topic-card-${groupEntries.first.topic.id}'),
          topic: groupEntries.first.topic,
          entries: groupEntries,
          progress: _progress,
          collapsed: _collapsedTopics.contains(groupEntries.first.topic.id),
          showGroupName: _query.groupId == null,
          hideItemGroupBadge: _query.groupId != null,
          onToggle: () => setState(() {
            final id = groupEntries.first.topic.id;
            if (!_collapsedTopics.remove(id)) {
              _collapsedTopics.add(id);
            }
          }),
          onTopicAction: (a) => _onTopicAction(groupEntries.first.topic, a),
          onItemAction: _onAction,
        ),
    ];
  }

  Widget _list(AppStrings s) {
    if (_loading && _entries.isEmpty) {
      return ListView(children: const [
        Padding(
          padding: EdgeInsets.all(48),
          child: Center(child: CircularProgressIndicator()),
        ),
      ]);
    }
    if (_notAvailable) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          EmptyStateIllustration(
            title: s.tabMaterials,
            subtitle: s.featureNotAvailable,
          ),
        ],
      );
    }
    if (_error != null && _entries.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            formatUserError(_error!, s),
            key: const Key('materialsError'),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.dangerFg),
          ),
          Center(
            child: TextButton(onPressed: () => _reload(), child: Text(s.retry)),
          ),
        ],
      );
    }
    if (_entries.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          EmptyStateIllustration(
            title: s.contentEmpty,
            subtitle: s.contentEmptyHint,
          ),
        ],
      );
    }
    final rows = _rows(s);
    return ListView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 92),
      children: [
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

/// Карточка-аккордеон темы с быстрыми действиями («+» и «⋮» уровня темы).
class _TopicAccordionCard extends StatelessWidget {
  const _TopicAccordionCard({
    super.key,
    required this.topic,
    required this.entries,
    required this.progress,
    required this.collapsed,
    required this.showGroupName,
    required this.hideItemGroupBadge,
    required this.onToggle,
    required this.onTopicAction,
    required this.onItemAction,
  });

  final Topic topic;
  final List<ContentEntry> entries;
  final Map<int, ItemProgress> progress;
  final bool collapsed;
  final bool showGroupName;
  final bool hideItemGroupBadge;
  final VoidCallback onToggle;
  final void Function(_TopicAction action) onTopicAction;
  final void Function(ContentEntry entry, ItemAction action) onItemAction;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final datePart =
        topic.lessonDate == null ? s.freeTopic : s.lessonOn(topic.lessonDate!);
    final countPart = s.tr3(
      '${entries.length} эл.',
      '${entries.length} унс.',
      '${entries.length} items',
    );
    final subtitle = showGroupName
        ? '${topic.groupName} · $datePart · $countPart'
        : '$datePart · $countPart';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: collapsed
                  ? cs.surface
                  : context.infoBg.withValues(alpha: 0.45),
              child: InkWell(
                key: ValueKey('topic-toggle-${topic.id}'),
                onTap: onToggle,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              topic.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: cs.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: context.inkSubtle,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: ValueKey('topic-add-${topic.id}'),
                        tooltip: s.tr3(
                          'Добавить в тему',
                          'Ба мавзӯъ илова кардан',
                          'Add to topic',
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => onTopicAction(_TopicAction.add),
                        icon: Icon(Icons.add_circle_outline,
                            size: 20, color: cs.primary),
                      ),
                      PopupMenuButton<_TopicAction>(
                        key: ValueKey('topic-menu-${topic.id}'),
                        onSelected: onTopicAction,
                        icon: Icon(Icons.more_vert,
                            size: 19, color: context.inkSubtle),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: _TopicAction.add,
                            child: Text(s.tr3('Добавить в тему',
                                'Ба мавзӯъ илова кардан', 'Add to topic')),
                          ),
                          PopupMenuItem(
                            value: _TopicAction.copyToGroup,
                            child: Text(s.actionCopyTopic),
                          ),
                          PopupMenuItem(
                            value: _TopicAction.preview,
                            child: Text(s.actionPreview),
                          ),
                        ],
                      ),
                      Icon(
                        collapsed
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.keyboard_arrow_up_rounded,
                        color: context.inkSubtle,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!collapsed)
              for (final e in entries)
                ContentItemTile(
                  key: ValueKey('item-${e.item.id}'),
                  entry: e,
                  progress: progress[e.item.id],
                  embeddedInTopic: true,
                  hideGroupBadge: hideItemGroupBadge,
                  onAction: (a) => onItemAction(e, a),
                ),
          ],
        ),
      ),
    );
  }
}
