import 'package:flutter/material.dart';

import '../../app/design/paginated_list.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'center_switcher.dart';
import 'course_detail_screen.dart';
import 'group_course_widgets.dart';
import 'materials_edu_style.dart';
import 'review_queue_screen.dart';

/// Подпись уровня курса.
String courseLevelLabel(AppStrings s, String level) => switch (level) {
      'beginner' => s.levelBeginner,
      'intermediate' => s.levelIntermediate,
      'advanced' => s.levelAdvanced,
      _ => level,
    };

/// Бейдж «передан в центр X» для карточки курса.
class TransferBadge extends StatelessWidget {
  const TransferBadge({
    super.key,
    required this.text,
    this.icon,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String text;
  final IconData? icon;
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? context.successBg;
    final fg = foregroundColor ?? context.successFg;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: icon == null
          ? Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            )
          : LayoutBuilder(
              builder: (ctx, c) {
                final label = Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                );
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 12, color: fg),
                    const SizedBox(width: 4),
                    if (c.hasBoundedWidth) Flexible(child: label) else label,
                  ],
                );
              },
            ),
    );
  }
}

/// Открывает форму создания личного курса; возвращает созданный курс или null.
Future<Course?> showCreateCourseSheet(
  BuildContext context,
  AppState appState,
) {
  return showModalBottomSheet<Course>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => _CreateCourseSheet(appState: appState),
  );
}

/// Режим библиотеки курсов (верхние вкладки «Мои курсы» / «Каталог центра»).
enum LibraryMode { mine, catalog }

/// Сортировка курсов в библиотеке.
enum LibrarySort { recent, az, size }

/// Единый компонент библиотеки курсов для вкладок «Мои курсы» и «Каталог центра»:
/// строка контекста центра (в каталоге при >1 центре), поиск, фильтры,
/// закрепление избранных курсов сверху и быстрый предпросмотр.
class CourseLibraryView extends StatefulWidget {
  const CourseLibraryView({
    super.key,
    required this.appState,
    this.mode = LibraryMode.mine,
    this.embedded = true,
    this.onReloadSignal,
    this.headerTop,
    this.useEduGridHeader = false,
    this.eduGridColors,
    this.onCourseAttached,
  });

  final AppState appState;
  final LibraryMode mode;
  final bool embedded;
  final ValueNotifier<int>? onReloadSignal;
  final Widget? headerTop;
  final bool useEduGridHeader;
  final List<Color>? eduGridColors;
  final void Function(int groupId)? onCourseAttached;

  @override
  State<CourseLibraryView> createState() => _CourseLibraryViewState();
}

class _CourseLibraryViewState extends State<CourseLibraryView> {
  final _searchCtrl = TextEditingController();
  List<Course> _mine = const [];
  List<Course> _centerList = const [];
  List<TeacherGroup> _allGroups = const [];
  bool _loading = true;
  bool _notAvailable = false;
  Object? _error;
  int? _centerId;

  String _search = '';
  LibrarySort _sort = LibrarySort.recent;
  String? _subject;
  String? _level;
  bool _onlyFav = false;
  bool _onlyAttached = false;
  bool _onlyShared = false;
  bool _onlyArchive = false;
  bool _onlyCopies = false;
  final Set<int> _favIds = {};

  @override
  void initState() {
    super.initState();
    final centers = widget.appState.teaching.teacherMemberships();
    _centerId = widget.appState.session?.tenantId ??
        (centers.isEmpty ? null : centers.first.tenantId);
    widget.onReloadSignal?.addListener(_onSignal);
    _load();
  }

  @override
  void didUpdateWidget(covariant CourseLibraryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.onReloadSignal, widget.onReloadSignal)) {
      oldWidget.onReloadSignal?.removeListener(_onSignal);
      widget.onReloadSignal?.addListener(_onSignal);
    }
    final activeCenter = widget.appState.session?.tenantId;
    if (activeCenter != null && activeCenter != _centerId) {
      _centerId = activeCenter;
      _load();
    }
    if (oldWidget.mode != widget.mode) {
      final subjects = _availableSubjects(_baseListFor(widget.mode));
      if (_subject != null && !subjects.contains(_subject)) {
        _subject = null;
      }
    }
  }

  @override
  void dispose() {
    widget.onReloadSignal?.removeListener(_onSignal);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSignal() => _load();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _notAvailable = false;
    });
    try {
      final app = widget.appState;
      final res = await Future.wait<Object>([
        app.listMyCourses(),
        app.teaching.groupsAcrossCenters(),
        if (_centerId != null) app.listCenterCourses(_centerId!),
      ]);
      if (!mounted) return;
      final across = res[1] as List<dynamic>;
      final mergedGroups = <TeacherGroup>[
        for (final cg in across) ...(cg.groups as List<TeacherGroup>),
      ];
      setState(() {
        _mine = res[0] as List<Course>;
        _allGroups = mergedGroups.isNotEmpty ? mergedGroups : app.groups;
        _centerList = res.length > 2 ? res[2] as List<Course> : const [];
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (e is ApiException && e.isNotAvailable) {
          _notAvailable = true;
        } else {
          _error = e;
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCourse(Course c) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CourseDetailScreen(
          appState: widget.appState,
          course: c,
          onTagTap: (tag) {
            setState(() {
              _searchCtrl.text = tag;
              _search = tag;
            });
          },
          onAttachedGroup: widget.onCourseAttached,
        ),
      ),
    );
    if (mounted) _load();
  }

  List<Course> _baseListFor(LibraryMode mode) {
    if (mode == LibraryMode.mine) {
      return _mine
          .where((c) => c.archived == _onlyArchive)
          .toList(growable: false);
    }
    return _centerList
        .where((c) => c.isMineInCenter ? _onlyCopies : c.allowed)
        .toList(growable: false);
  }

  List<String> _availableSubjects(List<Course> source) {
    final out = <String>[];
    for (final c in source) {
      final sub = c.subject.trim();
      if (sub.isNotEmpty && !out.contains(sub)) out.add(sub);
    }
    return out;
  }

  List<String> _attachedGroupNames(Course c) {
    final pool =
        _allGroups.isNotEmpty ? _allGroups : widget.appState.groups;
    return [
      for (final g in pool)
        if (g.courseId == c.id) g.name,
    ];
  }

  bool _isAttached(Course c) {
    final pool =
        _allGroups.isNotEmpty ? _allGroups : widget.appState.groups;
    return pool.any((g) => g.courseId == c.id);
  }

  bool _isShared(Course c) => widget.mode == LibraryMode.mine
      ? c.transfers.isNotEmpty
      : c.transferStatus != null || c.sourceCourseId != null;

  int get _filterCount =>
      (_subject != null ? 1 : 0) +
      (_level != null ? 1 : 0) +
      (_onlyFav ? 1 : 0) +
      (_onlyAttached ? 1 : 0) +
      (_onlyShared ? 1 : 0) +
      (widget.mode == LibraryMode.mine
          ? (_onlyArchive ? 1 : 0)
          : (_onlyCopies ? 1 : 0)) +
      (_sort != LibrarySort.recent ? 1 : 0);

  void _resetFilters() {
    setState(() {
      _searchCtrl.clear();
      _search = '';
      _sort = LibrarySort.recent;
      _subject = null;
      _level = null;
      _onlyFav = false;
      _onlyAttached = false;
      _onlyShared = false;
      _onlyArchive = false;
      _onlyCopies = false;
    });
  }

  List<Course> _filteredList() {
    final q = _search.trim().toLowerCase();
    final base = _baseListFor(widget.mode);
    final list = base.where((c) {
      if (_subject != null && c.subject != _subject) return false;
      if (_level != null && c.level != _level) return false;
      if (_onlyFav && !_favIds.contains(c.id)) return false;
      if (_onlyAttached && !_isAttached(c)) return false;
      if (_onlyShared && !_isShared(c)) return false;
      if (q.isNotEmpty) {
        final match = c.title.toLowerCase().contains(q) ||
            c.subject.toLowerCase().contains(q) ||
            c.authorName.toLowerCase().contains(q) ||
            c.tags.any((t) => t.toLowerCase().contains(q));
        if (!match) return false;
      }
      return true;
    }).toList();

    list.sort((a, b) {
      final fa = _favIds.contains(a.id) ? 1 : 0;
      final fb = _favIds.contains(b.id) ? 1 : 0;
      if (fa != fb) return fb - fa;
      switch (_sort) {
        case LibrarySort.az:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case LibrarySort.size:
          final cmp = b.itemCount.compareTo(a.itemCount);
          if (cmp != 0) return cmp;
          return a.recentOrder.compareTo(b.recentOrder);
        case LibrarySort.recent:
          final cmp = a.recentOrder.compareTo(b.recentOrder);
          if (cmp != 0) return cmp;
          return b.createdAt.compareTo(a.createdAt);
      }
    });
    return list;
  }

  void _toggleFav(Course c) {
    final s = L10n.of(context);
    final added = !_favIds.contains(c.id);
    setState(() {
      if (added) {
        _favIds.add(c.id);
      } else {
        _favIds.remove(c.id);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added
              ? s.tr3(
                  'Курс добавлен в избранное',
                  'Курс ба дӯстдоштаҳо илова шуд',
                  'Course added to favorites',
                )
              : s.tr3(
                  'Курс убран из избранного',
                  'Курс аз дӯстдоштаҳо хориҷ шуд',
                  'Course removed from favorites',
                ),
        ),
      ),
    );
  }

  void _applyTagFilter(String tag) {
    setState(() {
      _searchCtrl.text = tag;
      _search = tag;
    });
  }

  Future<void> _pickGroupForCourse(Course c) async {
    final groupId = await showAttachGroupsForCourseSheet(
      context,
      widget.appState,
      course: c,
    );
    if (groupId != null && mounted) {
      await _load();
      widget.onCourseAttached?.call(groupId);
    }
  }

  void _openPreview(Course c) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final tags = c.tags.isNotEmpty
        ? c.tags
        : <String>[
            if (c.subject.trim().isNotEmpty) c.subject.trim(),
            courseLevelLabel(s, c.level),
          ];
    final totalMin = EduStyle.courseTotalMinutes(c);
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    height: 96,
                    child: Image.asset(
                      EduStyle.courseCoverAsset(c),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: ctx.infoBg,
                        alignment: Alignment.center,
                        child: Icon(Icons.menu_book_outlined,
                            size: 32, color: cs.primary),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  c.title,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${c.subject} · ${courseLevelLabel(s, c.level)} · ${EduStyle.durText(totalMin)} · автор: ${c.authorName}',
                  style: TextStyle(fontSize: 12.5, color: ctx.inkSubtle),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _statPill(
                      ctx,
                      '${c.sectionCount} ${EduStyle.plural(c.sectionCount, 'раздел', 'раздела', 'разделов')}',
                    ),
                    _statPill(
                      ctx,
                      '${c.lessonCount} ${EduStyle.plural(c.lessonCount, 'урок', 'урока', 'уроков')}',
                    ),
                    _statPill(
                      ctx,
                      '${c.itemCount} ${EduStyle.plural(c.itemCount, 'элемент', 'элемента', 'элементов')}',
                    ),
                    _statPill(
                      ctx,
                      '${c.tests.length} ${EduStyle.plural(c.tests.length, 'тест', 'теста', 'тестов')}',
                    ),
                  ],
                ),
                if (c.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    c.description,
                    style: TextStyle(fontSize: 13.5, color: ctx.ink),
                  ),
                ],
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in tags)
                        InkWell(
                          borderRadius: BorderRadius.circular(7),
                          onTap: () {
                            Navigator.pop(ctx);
                            _applyTagFilter(tag);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: EduStyle.courseTagBg(ctx),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              tag,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: EduStyle.courseTagFg(ctx),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                if (c.canAttach) ...[
                  FilledButton(
                    key: ValueKey('preview-attach-${c.id}'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _pickGroupForCourse(c);
                    },
                    child: const Text('Привязать к группе'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: ValueKey('preview-open-${c.id}'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openCourse(c);
                    },
                    child: const Text('Открыть курс'),
                  ),
                ] else
                  FilledButton(
                    key: ValueKey('preview-open-${c.id}'),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openCourse(c);
                    },
                    child: const Text('Открыть курс'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statPill(BuildContext ctx, String text, {bool highlighted = false}) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: highlighted ? ctx.infoBg : ctx.altSurface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: highlighted ? ctx.infoFg : ctx.ink,
          ),
        ),
      );

  void _openFiltersSheet(AppStrings s) {
    final subjects = _availableSubjects(_baseListFor(widget.mode));
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void apply(VoidCallback fn) {
            setState(fn);
            setSheetState(() {});
          }

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.tr3('Фильтры библиотеки', 'Филтрҳои китобхона',
                                'Library filters'),
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (_filterCount > 0)
                          TextButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _resetFilters();
                            },
                            child: Text(s.resetFilters),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _sheetLabel(ctx,
                                s.tr3('Сортировка', 'Тартибдиҳӣ', 'Sort by')),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                for (final opt in <(LibrarySort, String)>[
                                  (
                                    LibrarySort.recent,
                                    s.tr3('Недавние', 'Охирин', 'Recent')
                                  ),
                                  (LibrarySort.az, s.tr3('А–Я', 'А–Я', 'A–Z')),
                                  (
                                    LibrarySort.size,
                                    s.tr3('По числу элементов',
                                        'Аз рӯи шумораи унсурҳо', 'By items')
                                  ),
                                ])
                                  ChoiceChip(
                                    key: ValueKey('lib-sort-${opt.$1.name}'),
                                    label: Text(opt.$2),
                                    selected: _sort == opt.$1,
                                    onSelected: (_) =>
                                        apply(() => _sort = opt.$1),
                                  ),
                              ],
                            ),
                            if (subjects.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _sheetLabel(
                                  ctx, s.tr3('Предмет', 'Фан', 'Subject')),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  ChoiceChip(
                                    label: Text(s.tr3(
                                        'Все предметы', 'Ҳама фанҳо', 'All')),
                                    selected: _subject == null,
                                    onSelected: (_) =>
                                        apply(() => _subject = null),
                                  ),
                                  for (final sub in subjects)
                                    ChoiceChip(
                                      label: Text(sub),
                                      selected: _subject == sub,
                                      onSelected: (_) =>
                                          apply(() => _subject = sub),
                                    ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 12),
                            _sheetLabel(ctx, s.tr3('Уровень', 'Сатҳ', 'Level')),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                ChoiceChip(
                                  label: Text(s.tr3('Любой', 'Ҳар гуна', 'Any')),
                                  selected: _level == null,
                                  onSelected: (_) =>
                                      apply(() => _level = null),
                                ),
                                for (final lvl in const [
                                  'beginner',
                                  'intermediate',
                                  'advanced'
                                ])
                                  ChoiceChip(
                                    label: Text(courseLevelLabel(s, lvl)),
                                    selected: _level == lvl,
                                    onSelected: (_) =>
                                        apply(() => _level = lvl),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _sheetLabel(
                                ctx, s.tr3('Признаки', 'Нишонаҳо', 'Flags')),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                FilterChip(
                                  key: const Key('lib-flag-fav'),
                                  label: Text(s.tr3('Избранные', 'Дӯстдоштаҳо',
                                      'Favorites')),
                                  selected: _onlyFav,
                                  onSelected: (v) =>
                                      apply(() => _onlyFav = v),
                                ),
                                FilterChip(
                                  key: const Key('lib-flag-attached'),
                                  label: Text(s.tr3('Прикреплён к группе',
                                      'Ба гурӯҳ пайваст', 'Attached to group')),
                                  selected: _onlyAttached,
                                  onSelected: (v) =>
                                      apply(() => _onlyAttached = v),
                                ),
                                FilterChip(
                                  key: const Key('lib-flag-shared'),
                                  label: Text(s.tr3(
                                      'Передан в центр',
                                      'Ба марказ интиқол шуд',
                                      'Transferred to center')),
                                  selected: _onlyShared,
                                  onSelected: (v) =>
                                      apply(() => _onlyShared = v),
                                ),
                                if (widget.mode == LibraryMode.mine)
                                  FilterChip(
                                    key: const Key('lib-flag-archive'),
                                    label: Text(s.tr3('Архив', 'Бойгонӣ', 'Archive')),
                                    selected: _onlyArchive,
                                    onSelected: (v) =>
                                        apply(() => _onlyArchive = v),
                                  )
                                else
                                  FilterChip(
                                    key: const Key('lib-flag-copies'),
                                    label: Text(s.tr3(
                                        'Мои копии', 'Нусхаҳои ман', 'My copies')),
                                    selected: _onlyCopies,
                                    onSelected: (v) =>
                                        apply(() => _onlyCopies = v),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      key: const Key('lib-filters-apply'),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(
                        s.tr3(
                          'Показать курсов: ${_filteredList().length}',
                          'Нишон додани курсҳо: ${_filteredList().length}',
                          'Show courses: ${_filteredList().length}',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _sheetLabel(BuildContext ctx, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: ctx.inkSubtle),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final centers = widget.appState.teaching.teacherMemberships();
    final activeCenterName = widget.appState.session?.tenantName ??
        (centers.isEmpty ? '' : centers.first.tenantName);
    final base = _baseListFor(widget.mode);
    final filtered = _filteredList();
    final favCourses =
        filtered.where((c) => _favIds.contains(c.id)).toList(growable: false);
    final otherCourses =
        filtered.where((c) => !_favIds.contains(c.id)).toList(growable: false);

    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(
        color: widget.useEduGridHeader
            ? EduStyle.controlBorder(context)
            : context.hairline,
      ),
    );

    final headerContent = Padding(
      padding: EdgeInsets.fromLTRB(16, widget.headerTop != null ? 10 : 8, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.headerTop != null) ...[
            widget.headerTop!,
            const SizedBox(height: 10),
          ],
          if (widget.mode == LibraryMode.catalog && centers.length > 1) ...[
            Row(
              children: [
                Icon(Icons.apartment_outlined,
                    size: 16, color: context.inkSubtle),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    s.tr3(
                      'Центр «$activeCenterName»',
                      'Маркази «$activeCenterName»',
                      'Center "$activeCenterName"',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.inkSubtle,
                    ),
                  ),
                ),
                InkWell(
                  key: const Key('catalog-change-center'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: () =>
                      showCenterSwitcherSheet(context, widget.appState),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      s.tr3('Сменить', 'Иваз', 'Switch'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          if (widget.mode == LibraryMode.catalog) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8, left: 2),
              child: Text(
                s.tr3(
                  'Показаны курсы, которые центр разрешил вам использовать',
                  'Курсҳое нишон дода мешаванд, ки марказ иҷозат додааст',
                  'Showing courses approved for you by the center',
                ),
                style: TextStyle(fontSize: 12, color: context.inkSubtle),
              ),
            ),
          ],
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    key: const Key('lib-search-field'),
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _search = v),
                    decoration: InputDecoration(
                      hintText: s.tr3(
                        'Название, предмет, автор',
                        'Ном, фан, муаллиф',
                        'Title, subject, author',
                      ),
                      filled: true,
                      fillColor: widget.useEduGridHeader
                          ? EduStyle.controlFill(context)
                          : null,
                      border: fieldBorder,
                      enabledBorder: fieldBorder,
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: cs.primary, width: 1.6),
                      ),
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _search.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _search = '');
                              },
                            )
                          : null,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: _filterCount > 0
                    ? context.infoBg
                    : (widget.useEduGridHeader
                        ? EduStyle.controlFill(context)
                        : cs.surface),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  key: const Key('lib-filters-btn'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _openFiltersSheet(s),
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _filterCount > 0
                            ? cs.primary.withValues(alpha: 0.45)
                            : (widget.useEduGridHeader
                                ? EduStyle.controlBorder(context)
                                : context.hairline),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Icon(
                              Icons.tune,
                              size: 17,
                              color:
                                  _filterCount > 0 ? context.infoFg : cs.onSurface,
                            ),
                            if (_filterCount > 0)
                              Positioned(
                                key: const Key('lib-filters-count'),
                                top: -6,
                                right: -7,
                                child: Container(
                                  constraints: const BoxConstraints(
                                      minWidth: 16, minHeight: 16),
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 3),
                                  decoration: BoxDecoration(
                                    color: cs.primary,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '$_filterCount',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: cs.onPrimary,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 6),
                        Text(
                          s.tr3('Фильтры', 'Филтрҳо', 'Filters'),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _filterCount > 0
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: _filterCount > 0
                                ? context.infoFg
                                : cs.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_filterCount > 0 || _search.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (_subject != null)
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: context.infoBg,
                      label: Text(_subject!,
                          style:
                              TextStyle(fontSize: 11.5, color: context.infoFg)),
                      onDeleted: () => setState(() => _subject = null),
                    ),
                  if (_level != null)
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: context.infoBg,
                      label: Text(courseLevelLabel(s, _level!),
                          style:
                              TextStyle(fontSize: 11.5, color: context.infoFg)),
                      onDeleted: () => setState(() => _level = null),
                    ),
                  if (_onlyFav)
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: context.infoBg,
                      label: Text(
                          s.tr3('Избранные', 'Дӯстдоштаҳо', 'Favorites'),
                          style:
                              TextStyle(fontSize: 11.5, color: context.infoFg)),
                      onDeleted: () => setState(() => _onlyFav = false),
                    ),
                  if (_onlyAttached)
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: context.infoBg,
                      label: Text(
                          s.tr3('Прикреплён к группе', 'Ба гурӯҳ пайваст',
                              'Attached'),
                          style:
                              TextStyle(fontSize: 11.5, color: context.infoFg)),
                      onDeleted: () => setState(() => _onlyAttached = false),
                    ),
                  if (_onlyShared)
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: context.infoBg,
                      label: Text(
                          s.tr3('Передан в центр', 'Ба марказ', 'Shared'),
                          style:
                              TextStyle(fontSize: 11.5, color: context.infoFg)),
                      onDeleted: () => setState(() => _onlyShared = false),
                    ),
                  if (widget.mode == LibraryMode.mine && _onlyArchive)
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: context.infoBg,
                      label: Text(
                          s.tr3('Архив', 'Бойгонӣ', 'Archive'),
                          style:
                              TextStyle(fontSize: 11.5, color: context.infoFg)),
                      onDeleted: () => setState(() => _onlyArchive = false),
                    ),
                  if (widget.mode == LibraryMode.catalog && _onlyCopies)
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: context.infoBg,
                      label: Text(
                          s.tr3('Мои копии', 'Нусхаҳои ман', 'My copies'),
                          style:
                              TextStyle(fontSize: 11.5, color: context.infoFg)),
                      onDeleted: () => setState(() => _onlyCopies = false),
                    ),
                  if (_sort != LibrarySort.recent)
                    InputChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: context.infoBg,
                      label: Text(
                          _sort == LibrarySort.az
                              ? 'А–Я'
                              : s.tr3('По числу элементов',
                                  'Аз рӯи шумораи унсурҳо', 'By items'),
                          style:
                              TextStyle(fontSize: 11.5, color: context.infoFg)),
                      onDeleted: () =>
                          setState(() => _sort = LibrarySort.recent),
                    ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _resetFilters,
                    child: Text(s.resetFilters),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    return Column(
      children: [
        if (widget.useEduGridHeader)
          EduGridBackdrop(
            colors: widget.eduGridColors,
            showBottomBorder: true,
            child: headerContent,
          )
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border(bottom: BorderSide(color: context.hairline)),
            ),
            child: headerContent,
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
              children: [
                if (_loading && base.isEmpty && !_notAvailable)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_notAvailable)
                  EmptyStateIllustration(
                    title: widget.mode == LibraryMode.mine
                        ? s.coursesMine
                        : s.tr3('Каталог центра', 'Феҳристи марказ',
                            'Center catalog'),
                    subtitle: s.featureNotAvailable,
                  )
                else if (_error != null)
                  Column(
                    children: [
                      Text(formatUserError(_error!, s),
                          style: TextStyle(color: context.dangerFg)),
                      TextButton(onPressed: _load, child: Text(s.retry)),
                    ],
                  )
                else if (filtered.isEmpty)
                  EmptyStateIllustration(
                    title: s.coursesEmpty,
                    subtitle: base.isEmpty
                        ? (widget.mode == LibraryMode.mine
                            ? s.coursesEmptyHint
                            : s.coursesEmptyCenterHint)
                        : s.tr3(
                            'По текущим фильтрам ничего нет.',
                            'Аз рӯи филтрҳои ҷорӣ чизе ёфт нашуд.',
                            'Nothing matches current filters.',
                          ),
                    actionLabel: base.isNotEmpty ? s.resetFilters : null,
                    onAction: base.isNotEmpty ? _resetFilters : null,
                  )
                else ...[
                  if (filtered.length != base.length)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8, left: 2),
                      child: Text(
                        s.tr3(
                          'Показано ${filtered.length} из ${base.length}',
                          'Нишон дода шуд ${filtered.length} аз ${base.length}',
                          'Showing ${filtered.length} of ${base.length}',
                        ),
                        style:
                            TextStyle(fontSize: 12, color: context.inkSubtle),
                      ),
                    ),
                  if (favCourses.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8, left: 2),
                      child: Row(
                        children: [
                          Icon(Icons.star,
                              size: 14,
                              color: EduStyle.starColor(context, active: true)),
                          const SizedBox(width: 5),
                          Text(
                            s.tr3('Избранные', 'Дӯстдоштаҳо', 'Favorites'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: context.inkSubtle,
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (final c in favCourses)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _CourseCard(
                          course: c,
                          attachedGroups: _attachedGroupNames(c),
                          favorite: true,
                          onToggleFavorite: () => _toggleFav(c),
                          onPreview: () => _openPreview(c),
                          onTagTap: _applyTagFilter,
                          onTap: () => _openCourse(c),
                        ),
                      ),
                    if (otherCourses.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8, left: 2),
                        child: Text(
                          s.tr3('Остальные', 'Боқимондаҳо', 'Other'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: context.inkSubtle,
                          ),
                        ),
                      ),
                  ],
                  if (otherCourses.isNotEmpty)
                    PaginatedSection<Course>(
                      items: otherCourses,
                      resetKey:
                          '${widget.mode.name}|$_centerId|$_search|${_sort.name}|$_subject|$_level|$_onlyFav|$_onlyAttached|$_onlyShared|$_onlyArchive|$_onlyCopies|${otherCourses.length}',
                      itemBuilder: (context, c, _) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _CourseCard(
                          course: c,
                          attachedGroups: _attachedGroupNames(c),
                          favorite: _favIds.contains(c.id),
                          onToggleFavorite: () => _toggleFav(c),
                          onPreview: () => _openPreview(c),
                          onTagTap: _applyTagFilter,
                          onTap: () => _openCourse(c),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// «Мои курсы»: личные курсы преподавателя и каталог курсов выбранного центра
/// (туда попадают переданные копии). Создание курса, очередь ручной проверки.
/// Запросы: личные курсы 1, каталог центра 1 (по выбору центра), очередь проверки 1 (для счётчика).
class MyCoursesScreen extends StatefulWidget {
  const MyCoursesScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<MyCoursesScreen> createState() => _MyCoursesScreenState();
}

class _MyCoursesScreenState extends State<MyCoursesScreen> {
  List<Course> _mine = const [];
  List<Course> _centerList = const [];
  int _pendingReviews = 0;
  bool _loading = true;
  bool _notAvailable = false;
  Object? _error;
  bool _showCenter = false;
  int? _centerId;

  @override
  void initState() {
    super.initState();
    final centers = widget.appState.teaching.teacherMemberships();
    _centerId = widget.appState.session?.tenantId ??
        (centers.isEmpty ? null : centers.first.tenantId);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _notAvailable = false;
    });
    try {
      final app = widget.appState;
      final res = await Future.wait<Object>([
        app.listMyCourses(),
        app.listPendingReviews(),
        if (_centerId != null) app.listCenterCourses(_centerId!),
      ]);
      if (!mounted) return;
      setState(() {
        _mine = res[0] as List<Course>;
        _pendingReviews = (res[1] as List).length;
        _centerList = res.length > 2 ? res[2] as List<Course> : const [];
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (e is ApiException && e.isNotAvailable) {
          _notAvailable = true;
        } else {
          _error = e;
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final created = await showCreateCourseSheet(context, widget.appState);
    if (created != null) {
      await _load();
      if (mounted) _openCourse(created);
    }
  }

  Future<void> _openCourse(Course c) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CourseDetailScreen(appState: widget.appState, course: c),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final centers = widget.appState.teaching.teacherMemberships();
    final list = _showCenter ? _centerList : _mine;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.myCoursesTitle),
        actions: [
          IconButton(
            tooltip: s.reviewQueueTitle,
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ReviewQueueScreen(appState: widget.appState)));
              if (mounted) _load();
            },
            icon: Badge(
              isLabelVisible: _pendingReviews > 0,
              label: Text('$_pendingReviews'),
              child: const Icon(Icons.rate_review_outlined),
            ),
          ),
        ],
      ),
      floatingActionButton: _notAvailable
          ? null
          : FloatingActionButton.extended(
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: Text(s.createCourse),
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
          children: [
            if (_loading && _mine.isEmpty && !_notAvailable)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_notAvailable)
              EmptyStateIllustration(
                title: s.myCoursesTitle,
                subtitle: s.featureNotAvailable,
              )
            else if (_error != null)
              Column(
                children: [
                  Text(formatUserError(_error!, s),
                      style: TextStyle(color: context.dangerFg)),
                  TextButton(onPressed: _load, child: Text(s.retry)),
                ],
              )
            else ...[
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(s.coursesMine)),
                  ButtonSegment(value: true, label: Text(s.coursesInCenter)),
                ],
                selected: {_showCenter},
                onSelectionChanged: (v) =>
                    setState(() => _showCenter = v.first),
              ),
              if (_showCenter && centers.length > 1) ...[
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final m in centers) ...[
                        ChoiceChip(
                          label: Text(m.tenantName),
                          selected: _centerId == m.tenantId,
                          onSelected: (_) {
                            setState(() => _centerId = m.tenantId);
                            _load();
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (list.isEmpty)
                EmptyStateIllustration(
                  title: s.coursesEmpty,
                  subtitle: _showCenter
                      ? s.coursesEmptyCenterHint
                      : s.coursesEmptyHint,
                )
              else
                PaginatedSection<Course>(
                  items: list,
                  resetKey: '$_showCenter|$_centerId',
                  itemBuilder: (context, c, _) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _CourseCard(
                        course: c, onTap: () => _openCourse(c)),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.course,
    required this.onTap,
    this.attachedGroups = const [],
    this.favorite = false,
    this.onToggleFavorite,
    this.onPreview,
    this.onTagTap,
  });

  final Course course;
  final VoidCallback onTap;
  final List<String> attachedGroups;
  final bool favorite;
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
      '$lessonsCnt ${EduStyle.plural(lessonsCnt, 'урок', 'урока', 'уроков')} · $itemsCnt эл. · $testsCnt ${EduStyle.plural(testsCnt, 'тест', 'теста', 'тестов')}',
      '$lessonsCnt дарс · $itemsCnt унс. · $testsCnt санҷиш',
      '$lessonsCnt lessons · $itemsCnt items · $testsCnt tests',
    );
    return DecoratedBox(
      decoration: EduStyle.cardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(LiniyaRadii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(LiniyaRadii.card),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child: Image.asset(
                      EduStyle.courseCoverAsset(course),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: context.infoBg,
                        alignment: Alignment.center,
                        child: Icon(Icons.menu_book_outlined,
                            size: 24, color: context.infoFg),
                      ),
                    ),
                  ),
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
                        style: TextStyle(fontSize: 12, color: context.inkSubtle),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final t in course.transfers)
                            TransferBadge(
                              text: s.transferredToCenter(t.centerName),
                              icon: Icons.send_rounded,
                            ),
                          if (!course.isPersonal && course.transferStatus != null)
                            TransferBadge(
                              text: course.isMineInCenter
                                  ? s.tr3('моя копия в центре',
                                      'нусхаи ман дар марказ', 'my center copy')
                                  : s.transferredFromTeacher,
                              icon: Icons.person_outline,
                            ),
                          for (final gName in attachedGroups)
                            TransferBadge(
                              text: s.tr3('группа: $gName', 'гурӯҳ: $gName',
                                  'group: $gName'),
                              icon: Icons.groups_outlined,
                              backgroundColor: context.infoBg,
                              foregroundColor: context.infoFg,
                            ),
                          if (course.archived)
                            TransferBadge(
                              text: s.tr3('В архиве', 'Дар бойгонӣ', 'Archived'),
                              icon: Icons.archive_outlined,
                              backgroundColor: context.hairline,
                              foregroundColor: context.inkSubtle,
                            ),
                          LayoutBuilder(
                            builder: (ctx, c) {
                              final stats = Text(
                                statsLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 12, color: context.inkSubtle),
                              );
                              return Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.menu_book_outlined,
                                      size: 13, color: context.inkSubtle),
                                  const SizedBox(width: 4),
                                  if (c.hasBoundedWidth)
                                    Flexible(child: stats)
                                  else
                                    stats,
                                ],
                              );
                            },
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
                          onPressed: onToggleFavorite,
                          visualDensity: VisualDensity.compact,
                          constraints:
                              const BoxConstraints(minWidth: 34, minHeight: 34),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            favorite ? Icons.star : Icons.star_border,
                            size: 20,
                            color: EduStyle.starColor(context, active: favorite),
                          ),
                        ),
                      if (onPreview != null)
                        IconButton(
                          key: ValueKey('course-preview-${course.id}'),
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

class _CreateCourseSheet extends StatefulWidget {
  const _CreateCourseSheet({required this.appState});

  final AppState appState;

  @override
  State<_CreateCourseSheet> createState() => _CreateCourseSheetState();
}

class _CreateCourseSheetState extends State<_CreateCourseSheet> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _subject = TextEditingController();
  String _level = 'beginner';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _subject.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final c = await widget.appState.createCourse(
        title: _title.text,
        description: _desc.text,
        subject: _subject.text,
        level: _level,
      );
      if (mounted) Navigator.pop(context, c);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = formatUserError(e, s);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.createCourse,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: InputDecoration(labelText: s.courseTitleLabel),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _subject,
              decoration: InputDecoration(labelText: s.courseSubjectLabel),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _desc,
              maxLines: 3,
              decoration: InputDecoration(labelText: s.courseDescriptionLabel),
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'beginner', label: Text(s.levelBeginner)),
                ButtonSegment(
                    value: 'intermediate', label: Text(s.levelIntermediate)),
                ButtonSegment(value: 'advanced', label: Text(s.levelAdvanced)),
              ],
              selected: {_level},
              onSelectionChanged: (v) => setState(() => _level = v.first),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: context.dangerFg)),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}

/// Карточка входа в «Мои курсы» во вкладке «Материалы».
class MyCoursesEntryCard extends StatelessWidget {
  const MyCoursesEntryCard({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => MyCoursesScreen(appState: appState),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.hairline),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: context.infoBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.menu_book_outlined,
                    size: 20,
                    color: cs.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.myCoursesTitle,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        s.myCoursesSubtitle,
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
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: context.inkSubtle),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
