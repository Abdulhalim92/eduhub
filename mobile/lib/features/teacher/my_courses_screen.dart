import 'package:flutter/material.dart';

import '../../app/design/paginated_list.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'course_detail_screen.dart';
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
  const TransferBadge({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: context.successBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: context.successFg)),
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

/// Единый экран библиотеки курсов без вложенных вкладок:
/// вертикальные секции «Мои курсы» и «Каталог центра».
class CourseLibraryView extends StatefulWidget {
  const CourseLibraryView({
    super.key,
    required this.appState,
    this.embedded = true,
    this.onReloadSignal,
  });

  final AppState appState;
  final bool embedded;
  final ValueNotifier<int>? onReloadSignal;

  @override
  State<CourseLibraryView> createState() => _CourseLibraryViewState();
}

class _CourseLibraryViewState extends State<CourseLibraryView> {
  List<Course> _mine = const [];
  List<Course> _centerList = const [];
  bool _loading = true;
  bool _notAvailable = false;
  Object? _error;
  int? _centerId;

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
  }

  @override
  void dispose() {
    widget.onReloadSignal?.removeListener(_onSignal);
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
        if (_centerId != null) app.listCenterCourses(_centerId!),
      ]);
      if (!mounted) return;
      setState(() {
        _mine = res[0] as List<Course>;
        _centerList = res.length > 1 ? res[1] as List<Course> : const [];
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
    final cs = Theme.of(context).colorScheme;
    final centers = widget.appState.teaching.teacherMemberships();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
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
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr3('Мои курсы', 'Курсҳои ман', 'My courses'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                      Text(
                        s.tr3(
                          'Личные программы и тесты',
                          'Барномаҳо ва санҷишҳои шахсӣ',
                          'Personal courses and quizzes',
                        ),
                        style: TextStyle(fontSize: 12, color: context.inkSubtle),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  key: const Key('library-create-course'),
                  onPressed: _create,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(s.createCourse),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_mine.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: EmptyStateIllustration(
                  title: s.coursesEmpty,
                  subtitle: s.coursesEmptyHint,
                ),
              )
            else
              PaginatedSection<Course>(
                items: _mine,
                resetKey: 'mine|${_mine.length}',
                itemBuilder: (context, c, _) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _CourseCard(course: c, onTap: () => _openCourse(c)),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              s.tr3('Каталог центра', 'Феҳристи марказ', 'Center catalog'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              s.tr3(
                'Методические курсы и переданные копии',
                'Курсҳои методӣ ва нусхаҳои интиқолшуда',
                'Methodology courses and shared copies',
              ),
              style: TextStyle(fontSize: 12, color: context.inkSubtle),
            ),
            if (centers.length > 1) ...[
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
            const SizedBox(height: 8),
            if (_centerList.isEmpty)
              EmptyStateIllustration(
                title: s.coursesEmpty,
                subtitle: s.coursesEmptyCenterHint,
              )
            else
              PaginatedSection<Course>(
                items: _centerList,
                resetKey: 'center|$_centerId|${_centerList.length}',
                itemBuilder: (context, c, _) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _CourseCard(course: c, onTap: () => _openCourse(c)),
                ),
              ),
          ],
        ],
      ),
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
  const _CourseCard({required this.course, required this.onTap});

  final Course course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(course.title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                '${course.subject} · ${courseLevelLabel(s, course.level)}',
                style: TextStyle(color: context.inkSubtle),
              ),
              Text(s.courseAuthor(course.authorName),
                  style: TextStyle(
                      fontSize: 12, color: context.inkSubtle)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final t in course.transfers)
                    TransferBadge(text: s.transferredToCenter(t.centerName)),
                  if (course.transferStatus != null)
                    TransferBadge(text: s.transferredFromTeacher),
                  Text(
                    '${s.materialsCount(course.materials.length)} · ${s.testsCount(course.tests.length)}',
                    style: TextStyle(
                        fontSize: 12, color: context.inkSubtle),
                  ),
                ],
              ),
            ],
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
