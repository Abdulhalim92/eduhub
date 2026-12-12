import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/design/paginator.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart' hide showAddMaterialSheet;
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/material_content_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'add_material_sheet.dart';
import 'assignment_editor_screen.dart';
import 'course_detail_screen.dart';
import 'group_course_widgets.dart';
import 'item_detail_screen.dart';
import 'material_edit_screen.dart';
import 'materials_dialogs.dart';
import 'materials_edu_style.dart';
import 'materials_item_tile.dart';
import 'my_courses_screen.dart';
import 'quiz_settings_sheets.dart';
import 'student_preview_screen.dart';

enum _MaterialsTab { groups, mine, catalog }

enum _TopicAction { add, copyToGroup, preview }

const int _allGroupsValue = -1;

/// Вкладка «Материалы» (вариант 2 прототипа):
/// единый 3-вкладочный переключатель («Занятия» | «Мои курсы» | «Каталог центра»),
/// компактная панель с выпадающим выбором группы, раскрывающимся поиском и фильтрами.
class MaterialsScreen extends StatefulWidget {
  const MaterialsScreen({
    super.key,
    required this.appState,
    this.pageSize = kPageSize,
    this.embeddedInShell = false,
  });

  final AppState appState;
  final int pageSize;
  final bool embeddedInShell;

  @override
  State<MaterialsScreen> createState() => _MaterialsScreenState();
}

class _MaterialsScreenState extends State<MaterialsScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _libraryReload = ValueNotifier<int>(0);
  Timer? _debounce;

  _MaterialsTab _tab = _MaterialsTab.groups;
  bool _searchOpen = false;
  int? _lastGroupId;
  int? _trackedCenterId;
  final Set<int> _collapsedTopics = {};

  ContentQuery _query = const ContentQuery();
  final List<ContentEntry> _entries = [];
  final Map<int, ItemProgress> _progress = {};
  List<Topic> _topics = const [];
  List<Course> _allCourses = const [];
  Map<int, String> _quizCourseTitle = const {};
  bool _coursesLoaded = false;
  int _total = 0;
  int _page = 1;
  int _wanted = 1;
  int _effectivePageSize = kPageSize;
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
    _trackedCenterId = _app.session?.tenantId;
    final focus = _app.takeMaterialsFocusGroup();
    if (focus != null) {
      _lastGroupId = focus;
      _query = _query.copyWith(groupId: focus);
    } else if (_app.groups.isNotEmpty) {
      final firstId = _app.groups.first.id;
      _lastGroupId = firstId;
      _query = _query.copyWith(groupId: firstId);
    }
    _app.addListener(_onAppChanged);
    _reload();
  }

  /// Переход из карточки группы или смена центра в приложении.
  void _onAppChanged() {
    if (!mounted) return;
    final newCenterId = _app.session?.tenantId;
    if (newCenterId != _trackedCenterId) {
      if (_app.isLoadingTeacherData) return;
      _trackedCenterId = newCenterId;
      _collapsedTopics.clear();
      final focus = _app.takeMaterialsFocusGroup();
      final nextId =
          focus ?? (_app.groups.isNotEmpty ? _app.groups.first.id : null);
      _lastGroupId = nextId;
      if (nextId != null) {
        _setQuery(_query.copyWith(groupId: nextId));
      } else {
        _setQuery(_query.copyWith(clearGroup: true, clearKind: _kindNeedsGroup));
      }
      return;
    }
    if (!_app.isLoadingTeacherData &&
        _query.groupId != null &&
        !_app.groups.any((g) => g.id == _query.groupId)) {
      final nextId = _app.groups.isNotEmpty ? _app.groups.first.id : null;
      _lastGroupId = nextId;
      if (nextId != null) {
        _setQuery(_query.copyWith(groupId: nextId));
      } else {
        _setQuery(_query.copyWith(clearGroup: true, clearKind: _kindNeedsGroup));
      }
      return;
    }
    final focus = _app.takeMaterialsFocusGroup();
    if (focus != null) {
      _lastGroupId = focus;
      if (_tab != _MaterialsTab.groups) {
        setState(() => _tab = _MaterialsTab.groups);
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

  /// Загружает страницу [page] (по умолчанию первую), темы и курсы для шапки и разделов.
  Future<void> _reload({bool keepPages = false, int? page}) async {
    final target = page ?? (keepPages ? _page : 1);
    final gen = ++_gen;
    _wanted = target;
    final reqPageSize =
        (_query.view == ContentView.byGroup && widget.pageSize == kPageSize)
            ? 1000
            : widget.pageSize;
    _effectivePageSize = reqPageSize;
    setState(() {
      _loading = _entries.isEmpty;
      _pageLoading = _entries.isNotEmpty;
      _error = null;
      _pageFailed = false;
    });
    try {
      var p = await _app.materials
          .page(_query, page: target, pageSize: reqPageSize);
      if (!mounted || gen != _gen) return;
      final last = pageCount(p.total, reqPageSize);
      if (p.entries.isEmpty && p.total > 0 && target > last) {
        p = await _app.materials
            .page(_query, page: last, pageSize: reqPageSize);
        if (!mounted || gen != _gen) return;
      }

      var topics = _topics;
      var courses = _allCourses;
      var quizTitles = _quizCourseTitle;
      var coursesLoaded = _coursesLoaded;
      try {
        final centerId = _app.session?.tenantId;
        final aux = await Future.wait<Object>([
          _app.materials.topics(groupId: _query.groupId),
          _app.listMyCourses(),
          if (centerId != null) _app.listCenterCourses(centerId),
        ]);
        if (!mounted || gen != _gen) return;
        topics = aux[0] as List<Topic>;
        final myCourses = aux[1] as List<Course>;
        final centerCourses = aux.length > 2 ? aux[2] as List<Course> : const <Course>[];
        courses = [...myCourses, ...centerCourses];
        quizTitles = {
          for (final c in courses)
            for (final qt in c.tests) qt.id: c.title,
        };
        coursesLoaded = true;
      } catch (_) {
        // Вспомогательные вызовы курсов могут быть недоступны в частичных mock-тестах.
      }

      setState(() {
        _notAvailable = false;
        _entries
          ..clear()
          ..addAll(p.entries);
        _progress
          ..clear()
          ..addAll(p.progress);
        _topics = topics;
        _allCourses = courses;
        _quizCourseTitle = quizTitles;
        _coursesLoaded = coursesLoaded;
        _total = p.total;
        _page = clampPage(target, pageCount(p.total, reqPageSize));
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

  void _toggleSearch() {
    setState(() => _searchOpen = !_searchOpen);
    if (!_searchOpen) {
      _debounce?.cancel();
      if (_search.text.isNotEmpty || _query.search.isNotEmpty) {
        _search.clear();
        _setQuery(_query.copyWith(search: ''));
      }
    }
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

  // --- создание курса и действия ---

  Future<void> _createCourse() async {
    final created = await showCreateCourseSheet(context, _app);
    if (created != null && mounted) {
      _libraryReload.value++;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CourseDetailScreen(
            appState: _app,
            course: created,
            onAttachedGroup: (groupId) {
              setState(() => _tab = _MaterialsTab.groups);
              _selectGroup(groupId);
            },
          ),
        ),
      );
      if (mounted) {
        _libraryReload.value++;
        _reload(keepPages: true);
      }
    }
  }

  // --- действия над темой ---

  Future<void> _onTopicAction(Topic t, _TopicAction action) async {
    final s = L10n.of(context);
    switch (action) {
      case _TopicAction.add:
        final added = await showAddMaterialSheet(context, _app, topic: t);
        if (added == true && mounted) {
          _snack(s.itemSaved);
          _reload(keepPages: true);
        }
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
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ItemDetailScreen.groupItem(
            appState: _app,
            topic: e.topic,
            item: item,
            progress: _progress[item.id],
            courses: _allCourses,
          ),
        ));
        if (mounted) _reload(keepPages: true);
      case ItemAction.quizSettings:
        final sourceCourse = item.quizId == null
            ? null
            : _allCourses
                .where((c) => c.tests.any((qt) => qt.id == item.quizId))
                .firstOrNull;
        final changed = await showQuizGroupSettingsSheet(
          context,
          _app,
          topic: e.topic,
          item: item,
          sourceCourse: sourceCourse,
        );
        if (changed == true && mounted) _reload(keepPages: true);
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

  // --- построение ---

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final isGroups = _tab == _MaterialsTab.groups;
    final gridContinuation = widget.embeddedInShell
        ? EduStyle.headerContinuationGradient(context)
        : null;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _tab == _MaterialsTab.mine
          ? EduFab(
              key: const Key('materials-add-course'),
              onPressed: _createCourse,
              label: s.createCourse,
            )
          : null,
      body: isGroups
          ? Column(
              children: [
                _topHeader(s),
                PageLoadingBar(active: _pageLoading),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () => _reload(),
                    child: _list(s),
                  ),
                ),
              ],
            )
          : CourseLibraryView(
              appState: _app,
              mode: _tab == _MaterialsTab.mine
                  ? LibraryMode.mine
                  : LibraryMode.catalog,
              onReloadSignal: _libraryReload,
              headerTop: _workspaceSwitcher(s),
              useEduGridHeader: true,
              eduGridColors: gridContinuation,
              onCourseAttached: (groupId) {
                setState(() => _tab = _MaterialsTab.groups);
                _selectGroup(groupId);
              },
            ),
    );
  }

  Widget _topHeader(AppStrings s) {
    final cs = Theme.of(context).colorScheme;
    final groups = _app.groups;
    final statusActive = _query.status != null;
    final mediaActive = _query.media != null;
    final viewActive = _query.view != ContentView.byGroup;
    final filterCount =
        (statusActive ? 1 : 0) + (mediaActive ? 1 : 0) + (viewActive ? 1 : 0);
    final selectedGroup = _query.groupId == null
        ? null
        : groups.where((g) => g.id == _query.groupId).firstOrNull;
    final groupLabel = selectedGroup?.name ??
        s.tr3('Все группы', 'Ҳама гурӯҳҳо', 'All groups');
    final searchBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: EduStyle.controlBorder(context)),
    );

    return EduGridBackdrop(
      colors: widget.embeddedInShell
          ? EduStyle.headerContinuationGradient(context)
          : null,
      showBottomBorder: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _workspaceSwitcher(s),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: PopupMenuButton<int>(
                    key: const Key('materials-group-dropdown'),
                    initialValue: _query.groupId ?? _allGroupsValue,
                    onSelected: (v) =>
                        _selectGroup(v == _allGroupsValue ? null : v),
                    position: PopupMenuPosition.under,
                    offset: const Offset(0, 6),
                    itemBuilder: (ctx) => [
                      PopupMenuItem<int>(
                        key: const Key('group-opt-all'),
                        value: _allGroupsValue,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.tr3(
                                    'Все группы', 'Ҳама гурӯҳҳо', 'All groups'),
                                style: TextStyle(
                                  fontWeight: _query.groupId == null
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: _query.groupId == null
                                      ? cs.primary
                                      : cs.onSurface,
                                ),
                              ),
                            ),
                            if (_query.groupId == null)
                              Icon(Icons.check, size: 18, color: cs.primary),
                          ],
                        ),
                      ),
                      for (final g in groups)
                        PopupMenuItem<int>(
                          key: ValueKey('group-opt-${g.id}'),
                          value: g.id,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  g.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: _query.groupId == g.id
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: _query.groupId == g.id
                                        ? cs.primary
                                        : cs.onSurface,
                                  ),
                                ),
                              ),
                              if (_query.groupId == g.id)
                                Icon(Icons.check, size: 18, color: cs.primary),
                            ],
                          ),
                        ),
                    ],
                    child: Container(
                      height: 40,
                      padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
                      decoration: BoxDecoration(
                        color: context.isDark
                            ? LiniyaColors.darkSurface
                            : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _query.groupId != null
                              ? cs.primary
                              : (context.isDark
                                  ? LiniyaColors.darkBorder
                                  : LiniyaColors.slate200),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              groupLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                          Icon(Icons.arrow_drop_down,
                              size: 22, color: context.inkSubtle),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: _searchOpen
                      ? context.infoBg
                      : EduStyle.controlFill(context),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    key: const Key('materials-search-toggle'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: _toggleSearch,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _searchOpen
                              ? cs.primary
                              : EduStyle.controlBorder(context),
                          width: _searchOpen ? 1.4 : 1,
                        ),
                      ),
                      child: Icon(
                        Icons.search,
                        size: 20,
                        color: _searchOpen ? cs.primary : cs.onSurface,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Material(
                      color: filterCount > 0
                          ? context.infoBg
                          : EduStyle.controlFill(context),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        key: const Key('materials-filters-btn'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openFiltersSheet(s),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: filterCount > 0
                                  ? cs.primary
                                  : EduStyle.controlBorder(context),
                              width: filterCount > 0 ? 1.4 : 1,
                            ),
                          ),
                          child: Icon(
                            Icons.tune,
                            size: 20,
                            color: filterCount > 0 ? cs.primary : cs.onSurface,
                          ),
                        ),
                      ),
                    ),
                    if (filterCount > 0)
                      Positioned(
                        key: const Key('materials-filters-count'),
                        top: -5,
                        right: -5,
                        child: IgnorePointer(
                          child: Container(
                            constraints: const BoxConstraints(
                                minWidth: 17, minHeight: 17),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              color: cs.primary,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '$filterCount',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: cs.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _searchOpen
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: SizedBox(
                        height: 40,
                        child: TextField(
                          key: const Key('materials-search-field'),
                          controller: _search,
                          onChanged: (v) {
                            setState(() {});
                            _onSearch(v);
                          },
                          decoration: InputDecoration(
                            hintText: s.contentSearchHint,
                            filled: true,
                            fillColor: EduStyle.controlFill(context),
                            border: searchBorder,
                            enabledBorder: searchBorder,
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide:
                                  BorderSide(color: cs.primary, width: 1.6),
                            ),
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
                    )
                  : const SizedBox.shrink(),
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
                                ? s.tr3('По датам', 'Аз рӯи санаҳо', 'By date')
                                : s.tr3('Списком', 'Рӯйхат', 'Flat list'),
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
                          _setQuery(_query.groupId != null
                              ? ContentQuery(groupId: _query.groupId)
                              : const ContentQuery());
                        },
                        child: Text(s.resetFilters),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }

  Widget _workspaceSwitcher(AppStrings s) {
    final cs = Theme.of(context).colorScheme;
    final dark = context.isDark;
    Widget tab({
      required Key key,
      required String label,
      required _MaterialsTab target,
    }) {
      final selected = _tab == target;
      return Expanded(
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            if (_tab != target) setState(() => _tab = target);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
            decoration: BoxDecoration(
              color: selected ? cs.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: (dark ? Colors.black : LiniyaColors.heading)
                            .withValues(alpha: 0.08),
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
        color: dark
            ? LiniyaColors.darkSurface.withValues(alpha: 0.55)
            : Colors.white.withValues(alpha: 0.52),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          tab(
            key: const Key('materials-tab-groups'),
            label: s.tr3('Занятия', 'Дарсҳо', 'Lessons'),
            target: _MaterialsTab.groups,
          ),
          tab(
            key: const Key('materials-tab-mine'),
            label: s.tr3('Мои курсы', 'Курсҳои ман', 'My courses'),
            target: _MaterialsTab.mine,
          ),
          tab(
            key: const Key('materials-tab-catalog'),
            label: s.tr3('Каталог центра', 'Феҳристи марказ', 'Center catalog'),
            target: _MaterialsTab.catalog,
          ),
        ],
      ),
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
      backgroundColor: EduStyle.controlFill(context),
      side: BorderSide(
        color: selected ? cs.primary : EduStyle.controlBorder(context),
      ),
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
                    label: Text(s.tr3('По разделам курса',
                        'Аз рӯи бахшҳои курс', 'By course sections')),
                    selected: _query.view == ContentView.byGroup,
                    onSelected: (_) {
                      Navigator.pop(ctx);
                      _setQuery(_query.copyWith(view: ContentView.byGroup));
                    },
                  ),
                  ChoiceChip(
                    key: const Key('view-byLesson'),
                    label: Text(s.tr3('По датам', 'Аз рӯи санаҳо', 'By date')),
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

  Course? _courseById(int? id) {
    if (id == null) return null;
    for (final c in _allCourses) {
      if (c.id == id) return c;
    }
    return null;
  }

  Topic? _topicForLesson(TeacherGroup g, Course c, CourseLesson l) {
    for (final t in _topics) {
      if (t.groupId == g.id &&
          t.sourceCourseId == c.id &&
          t.sourceLessonId == l.id) {
        return t;
      }
    }
    for (final t in _topics) {
      if (t.groupId == g.id && t.title == l.title) return t;
    }
    return null;
  }

  String _todayIso() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  Future<void> _openCourseDetail(Course c) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CourseDetailScreen(
          appState: _app,
          course: c,
          onAttachedGroup: (groupId) => _selectGroup(groupId),
        ),
      ),
    );
    if (mounted) {
      _libraryReload.value++;
      _reload(keepPages: true);
    }
  }

  Widget _buildCourseBanner(AppStrings s, TeacherGroup g, Course c) {
    final cs = Theme.of(context).colorScheme;
    final todayIso = _todayIso();
    var total = 0;
    var done = 0;
    CourseLesson? nextLesson;
    Topic? nextTopic;

    for (final sec in c.sections) {
      for (final l in sec.lessons) {
        total++;
        final t = _topicForLesson(g, c, l);
        final held = t?.lessonDate != null &&
            (t!.lessonDate!.compareTo(todayIso) < 0 ||
                (t.lessonDate == todayIso && t.lessonId != null));
        if (held) {
          done++;
        } else if (nextLesson == null) {
          nextLesson = l;
          nextTopic = t;
        }
      }
    }

    final originText = c.isPersonal
        ? s.tr3('Мой курс', 'Курси ман', 'My course')
        : s.tr3(
            'Курс центра «${c.centerName}»',
            'Курси маркази «${c.centerName}»',
            'Center course "${c.centerName}"',
          );
    final progText = s.tr3(
      '$originText · проведено $done из $total ${EduStyle.plural(total, 'урока', 'уроков', 'уроков')}',
      '$originText · $done аз $total дарс гузашт',
      '$originText · $done of $total lessons',
    );

    final String nextText;
    if (total == 0) {
      nextText = s.tr3(
        'В курсе пока нет уроков',
        'Дар курс ҳоло дарс нест',
        'No lessons in course yet',
      );
    } else if (nextLesson != null) {
      final datePart = nextTopic?.lessonDate != null
          ? (nextTopic!.lessonDate == todayIso
              ? 'сегодня ${g.startTime}'
              : _formatProtoDate(nextTopic.lessonDate!))
          : (g.scheduleLabel.isNotEmpty
              ? g.scheduleLabel
              : s.tr3('дата не задана', 'сана муайян нест', 'date not set'));
      nextText = s.tr3(
        'Следующий урок: ${nextLesson.title} · $datePart',
        'Дарси навбатӣ: ${nextLesson.title} · $datePart',
        'Next lesson: ${nextLesson.title} · $datePart',
      );
    } else {
      nextText = s.tr3(
        'Все уроки проведены',
        'Ҳамаи дарсҳо гузаштанд',
        'All lessons completed',
      );
    }

    final ratio = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;
    final barColors = context.isDark
        ? const [LiniyaColors.brandBright, LiniyaColors.darkBrand]
        : const [Color(0xFF22A06A), LiniyaColors.brand];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        key: const Key('group-course-banner'),
        decoration: EduStyle.cardDecoration(context),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(LiniyaRadii.card),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openCourseDetail(c),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: context.infoBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      c.isPersonal
                          ? Icons.person_outline
                          : Icons.apartment_outlined,
                      size: 20,
                      color: context.infoFg,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          progText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.inkSubtle,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            height: 6,
                            width: double.infinity,
                            color: context.hairline,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: ratio,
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
                        const SizedBox(height: 6),
                        Text(
                          nextText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cs.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    key: const Key('group-course-banner-menu'),
                    icon: Icon(Icons.more_vert,
                        size: 20, color: context.inkSubtle),
                    onSelected: (act) async {
                      if (act == 'open') {
                        await _openCourseDetail(c);
                      } else if (act == 'replace') {
                        final ok = await showAttachCourseSheet(
                          context,
                          _app,
                          group: g,
                        );
                        if (ok == true && mounted) {
                          _libraryReload.value++;
                          _reload(keepPages: true);
                        }
                      } else if (act == 'detach') {
                        final ok = await showDetachCourseSheet(
                          context,
                          _app,
                          group: g,
                        );
                        if (ok == true && mounted) {
                          _libraryReload.value++;
                          _reload(keepPages: true);
                        }
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem<String>(
                        value: 'open',
                        child: Row(
                          children: [
                            const Icon(Icons.menu_book_outlined, size: 18),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(s.tr3('Открыть курс', 'Кушодани курс',
                                  'Open course')),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'replace',
                        child: Row(
                          children: [
                            const Icon(Icons.sync, size: 18),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(s.tr3('Заменить курс',
                                  'Иваз кардани курс', 'Replace course')),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'detach',
                        child: Row(
                          children: [
                            const Icon(Icons.link_off, size: 18),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(s.tr3('Открепить курс',
                                  'Ҷудо кардани курс', 'Detach course')),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _noCourseCard(AppStrings s, TeacherGroup g) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 24),
      decoration: EduStyle.cardDecoration(context),
      child: Column(
        children: [
          Icon(Icons.link_off, size: 34, color: context.inkSubtle),
          const SizedBox(height: 10),
          Text(
            s.tr3('Курс не привязан', 'Курс пайваст нашудааст',
                'No course attached'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            s.tr3(
              'Темы и материалы группы берутся из уроков курса. Привяжите свой курс или курс, который центр разрешил вам использовать.',
              'Мавзӯъҳо ва мавод аз дарсҳои курс гирифта мешаванд. Курси худ ё курси иҷозатдодаи марказро пайваст кунед.',
              'Topics and materials come from the course lessons. Attach your course or one allowed by the center.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: context.inkSubtle),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('no-course-attach-btn'),
            onPressed: () async {
              final ok =
                  await showAttachCourseSheet(context, _app, group: g);
              if (ok == true && mounted) {
                _libraryReload.value++;
                _reload(keepPages: true);
              }
            },
            icon: const Icon(Icons.link, size: 20),
            label: Text(
                s.tr3('Привязать курс', 'Пайваст кардани курс', 'Attach course')),
          ),
        ],
      ),
    );
  }

  Widget _emptyCourseCard(AppStrings s, Course c) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
      decoration: EduStyle.cardDecoration(context),
      child: Column(
        children: [
          Text(
            s.tr3('В курсе пока нет уроков', 'Дар курс ҳоло дарс нест',
                'No lessons in this course yet'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            c.isPersonal
                ? s.tr3(
                    'Откройте курс и добавьте раздел, урок и материалы — они сразу появятся в ленте группы.',
                    'Курсро кушоед ва бахшу дарс илова кунед — онҳо дар гурӯҳ пайдо мешаванд.',
                    'Open the course and add sections, lessons and materials — they will show up here.',
                  )
                : s.tr3(
                    'Центр ещё не наполнил этот курс.',
                    'Марказ ин курсро ҳоло пур накардааст.',
                    'The center has not added lessons to this course yet.',
                  ),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: context.inkSubtle),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('empty-course-open-btn'),
            onPressed: () => _openCourseDetail(c),
            icon: const Icon(Icons.menu_book_outlined, size: 20),
            label: Text(
                s.tr3('Открыть курс', 'Кушодани курс', 'Open course')),
          ),
        ],
      ),
    );
  }

  List<Widget> _groupFeedWidgets(
    AppStrings s,
    TeacherGroup g,
    Course c,
    List<ContentEntry> groupEntries, {
    required bool showGroupName,
  }) {
    final byTopic = <int, List<ContentEntry>>{};
    for (final e in groupEntries) {
      byTopic.putIfAbsent(e.topic.id, () => []).add(e);
    }
    final plain = _query.kind == null &&
        _query.status == null &&
        _query.media == null &&
        _query.search.trim().isEmpty;

    final out = <Widget>[];
    final usedTopicIds = <int>{};
    var order = 0;

    for (var si = 0; si < c.sections.length; si++) {
      final sec = c.sections[si];
      final sectionCards = <Widget>[];
      for (final lesson in sec.lessons) {
        order++;
        final realTopic = _topicForLesson(g, c, lesson);
        if (realTopic != null) {
          usedTopicIds.add(realTopic.id);
        }
        final rows = realTopic != null
            ? (byTopic[realTopic.id] ?? const <ContentEntry>[])
            : const <ContentEntry>[];
        if (rows.isEmpty && !plain) continue;
        if (realTopic == null) continue;
        sectionCards.add(
          _TopicAccordionCard(
            key: ValueKey('topic-card-${realTopic.id}'),
            topic: realTopic,
            orderNumber: order,
            entries: rows,
            progress: _progress,
            quizCourseTitle: _quizCourseTitle,
            collapsed: _collapsedTopics.contains(realTopic.id),
            showGroupName: showGroupName,
            hideItemGroupBadge: !showGroupName,
            onToggle: () => setState(() {
              if (!_collapsedTopics.remove(realTopic.id)) {
                _collapsedTopics.add(realTopic.id);
              }
            }),
            onTopicAction: (a) => _onTopicAction(realTopic, a),
            onItemAction: _onAction,
          ),
        );
      }
      if (sectionCards.isNotEmpty) {
        out.add(EduSectionDivider(number: si + 1, title: sec.title));
        out.addAll(sectionCards);
      }
    }

    // Свободные / скопированные темы группы, не привязанные к урокам разделов.
    for (final entry in byTopic.entries) {
      if (usedTopicIds.contains(entry.key)) continue;
      final t = entry.value.first.topic;
      order++;
      out.add(
        _TopicAccordionCard(
          key: ValueKey('topic-card-${t.id}'),
          topic: t,
          orderNumber: t.order > 0 ? t.order : order,
          entries: entry.value,
          progress: _progress,
          quizCourseTitle: _quizCourseTitle,
          collapsed: _collapsedTopics.contains(t.id),
          showGroupName: showGroupName,
          hideItemGroupBadge: !showGroupName,
          onToggle: () => setState(() {
            if (!_collapsedTopics.remove(t.id)) {
              _collapsedTopics.add(t.id);
            }
          }),
          onTopicAction: (a) => _onTopicAction(t, a),
          onItemAction: _onAction,
        ),
      );
    }

    return out;
  }

  /// Аккордеоны тем (в режимах `byGroup` и `byLesson`) или плоский список (`all`).
  List<Widget> _rows(AppStrings s) {
    final selectedGroup = _query.groupId == null
        ? null
        : _app.groups.where((g) => g.id == _query.groupId).firstOrNull;
    final attachedCourse = _courseById(selectedGroup?.courseId);

    if (_query.view == ContentView.all) {
      return [
        if (selectedGroup != null && attachedCourse != null)
          _buildCourseBanner(s, selectedGroup, attachedCourse),
        for (final e in _entries)
          ContentItemTile(
            key: ValueKey('item-${e.item.id}'),
            entry: e,
            progress: _progress[e.item.id],
            quizCourseTitle: e.item.quizId != null
                ? _quizCourseTitle[e.item.quizId]
                : null,
            showTopic: true,
            hideGroupBadge: _query.groupId != null,
            onAction: (a) => _onAction(e, a),
          ),
      ];
    }

    if (_query.view == ContentView.byGroup && _coursesLoaded) {
      if (selectedGroup != null && attachedCourse != null) {
        if (attachedCourse.lessonCount == 0) {
          return [
            _buildCourseBanner(s, selectedGroup, attachedCourse),
            _emptyCourseCard(s, attachedCourse),
          ];
        }
        final feed = _groupFeedWidgets(
          s,
          selectedGroup,
          attachedCourse,
          _entries,
          showGroupName: false,
        );
        return [
          _buildCourseBanner(s, selectedGroup, attachedCourse),
          if (feed.isEmpty)
            EmptyStateIllustration(
              title: s.contentEmpty,
              subtitle: s.tr3(
                'По текущим фильтрам ничего не найдено.',
                'Аз рӯи филтрҳои ҷорӣ чизе ёфт нашуд.',
                'Nothing matches current filters.',
              ),
              actionLabel: s.resetFilters,
              onAction: () {
                _search.clear();
                _setQuery(ContentQuery(groupId: _query.groupId));
              },
            )
          else
            ...feed,
        ];
      }

      if (selectedGroup == null) {
        final byGroup = <int, List<ContentEntry>>{};
        for (final e in _entries) {
          byGroup.putIfAbsent(e.topic.groupId, () => []).add(e);
        }
        final out = <Widget>[];
        final renderedGroupIds = <int>{};
        for (final g in _app.groups) {
          final c = _courseById(g.courseId);
          if (c == null) continue;
          final gEntries = byGroup[g.id] ?? const <ContentEntry>[];
          final feed = _groupFeedWidgets(
            s,
            g,
            c,
            gEntries,
            showGroupName: true,
          );
          if (feed.isEmpty) continue;
          renderedGroupIds.add(g.id);
          out.add(
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 10, 2, 4),
              child: Row(
                children: [
                  Icon(Icons.groups_outlined,
                      size: 15, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      g.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
          out.addAll(feed);
        }
        if (out.isNotEmpty) return out;
      }
    }

    final grouped = <int, List<ContentEntry>>{};
    for (final e in _entries) {
      grouped.putIfAbsent(e.topic.id, () => []).add(e);
    }

    var idx = 0;
    return [
      if (selectedGroup != null && attachedCourse != null)
        _buildCourseBanner(s, selectedGroup, attachedCourse),
      for (final groupEntries in grouped.values)
        _TopicAccordionCard(
          key: ValueKey('topic-card-${groupEntries.first.topic.id}'),
          topic: groupEntries.first.topic,
          orderNumber: groupEntries.first.topic.order > 0
              ? groupEntries.first.topic.order
              : ++idx,
          entries: groupEntries,
          progress: _progress,
          quizCourseTitle: _quizCourseTitle,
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
    if (_loading && _entries.isEmpty && !_coursesLoaded) {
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

    final selectedGroup = _query.groupId == null
        ? null
        : _app.groups.where((g) => g.id == _query.groupId).firstOrNull;
    final attachedCourse = _courseById(selectedGroup?.courseId);

    if (_coursesLoaded &&
        selectedGroup != null &&
        (!selectedGroup.hasCourse || attachedCourse == null)) {
      return ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 92),
        children: [_noCourseCard(s, selectedGroup)],
      );
    }

    final plain = _query.kind == null &&
        _query.status == null &&
        _query.media == null &&
        _query.search.trim().isEmpty;

    final canShowSectionFeed = _query.view == ContentView.byGroup &&
        attachedCourse != null &&
        (plain || attachedCourse.lessonCount == 0);

    if (_entries.isEmpty && !canShowSectionFeed) {
      return ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 92),
        children: [
          if (selectedGroup != null && attachedCourse != null)
            _buildCourseBanner(s, selectedGroup, attachedCourse),
          EmptyStateIllustration(
            title: s.contentEmpty,
            subtitle: s.tr3(
              'По текущим фильтрам ничего не найдено.',
              'Аз рӯи филтрҳои ҷорӣ чизе ёфт нашуд.',
              'Nothing matches current filters.',
            ),
            actionLabel: plain ? null : s.resetFilters,
            onAction: plain
                ? null
                : () {
                    _search.clear();
                    _setQuery(_query.groupId != null
                        ? ContentQuery(groupId: _query.groupId)
                        : const ContentQuery());
                  },
          ),
        ],
      );
    }

    final rows = _rows(s);
    final showPaginator = _query.view != ContentView.byGroup ||
        pageCount(_total, _effectivePageSize) > 1;
    return ListView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 92),
      children: [
        ...rows,
        if (showPaginator)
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

String _formatProtoDate(String raw) {
  final p = raw.split('-');
  if (p.length == 3 && p[0].length == 4) {
    return '${p[2].padLeft(2, '0')}.${p[1].padLeft(2, '0')}.${p[0]}';
  }
  return raw;
}

/// Карточка-аккордеон темы (Вариант 2: меню «⋮», номер урока/темы и анимированная стрелка).
class _TopicAccordionCard extends StatelessWidget {
  const _TopicAccordionCard({
    super.key,
    required this.topic,
    required this.orderNumber,
    required this.entries,
    required this.progress,
    required this.quizCourseTitle,
    required this.collapsed,
    required this.showGroupName,
    required this.hideItemGroupBadge,
    required this.onToggle,
    required this.onTopicAction,
    required this.onItemAction,
  });

  final Topic topic;
  final int orderNumber;
  final List<ContentEntry> entries;
  final Map<int, ItemProgress> progress;
  final Map<int, String> quizCourseTitle;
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
    final datePart = topic.lessonDate == null
        ? s.tr3('Урок не проведён', 'Дарс баргузор нашуд', 'Lesson not held')
        : s.lessonOn(_formatProtoDate(topic.lessonDate!));
    final countPart = entries.isEmpty
        ? s.tr3('нет материалов', 'мавод нест', 'no materials')
        : s.tr3(
            '${entries.length} эл.',
            '${entries.length} унс.',
            '${entries.length} items',
          );
    final subtitle = showGroupName
        ? '${topic.groupName} · $datePart · $countPart'
        : '$datePart · $countPart';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: EduStyle.cardDecoration(context),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LiniyaRadii.card),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                color: EduStyle.topicHeaderColor(context, collapsed: collapsed),
                child: InkWell(
                  key: ValueKey('topic-toggle-${topic.id}'),
                  onTap: onToggle,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          key: ValueKey('topic-order-${topic.id}'),
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: cs.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$orderNumber',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: cs.onPrimary,
                              fontFeatures: LiniyaType.tabular,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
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
                        PopupMenuButton<_TopicAction>(
                          key: ValueKey('topic-menu-${topic.id}'),
                          onSelected: onTopicAction,
                          icon: Icon(Icons.more_vert,
                              size: 19, color: context.inkSubtle),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              key: ValueKey('topic-menu-add-${topic.id}'),
                              value: _TopicAction.add,
                              child: Row(
                                children: [
                                  const Icon(Icons.add, size: 18),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(s.tr3('Добавить материал',
                                        'Мавод илова кардан', 'Add material')),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: _TopicAction.copyToGroup,
                              child: Row(
                                children: [
                                  const Icon(Icons.copy_outlined, size: 18),
                                  const SizedBox(width: 8),
                                  Flexible(child: Text(s.actionCopyTopic)),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: _TopicAction.preview,
                              child: Row(
                                children: [
                                  const Icon(Icons.visibility_outlined,
                                      size: 18),
                                  const SizedBox(width: 8),
                                  Flexible(child: Text(s.actionPreview)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        AnimatedRotation(
                          turns: collapsed ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            Icons.keyboard_arrow_up_rounded,
                            color: context.inkSubtle,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: collapsed
                    ? const SizedBox.shrink()
                    : entries.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 16),
                            child: Text(
                              s.tr3(
                                'В уроке пока нет материалов — добавьте через «⋯»',
                                'Дар ин дарс ҳоло мавод нест — тавассути «⋯» илова кунед',
                                'No materials in this lesson yet — add via "⋯"',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.inkSubtle,
                              ),
                            ),
                          )
                        : Column(
                            children: [
                              for (final e in entries)
                                ContentItemTile(
                                  key: ValueKey('item-${e.item.id}'),
                                  entry: e,
                                  progress: progress[e.item.id],
                                  quizCourseTitle: e.item.quizId != null
                                      ? quizCourseTitle[e.item.quizId]
                                      : null,
                                  embeddedInTopic: true,
                                  hideGroupBadge: hideItemGroupBadge,
                                  onAction: (a) => onItemAction(e, a),
                                ),
                            ],
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
