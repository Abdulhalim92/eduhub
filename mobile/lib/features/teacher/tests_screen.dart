import 'package:flutter/material.dart';

import '../../app/design/motion.dart';
import '../../app/design/paginated_list.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'my_courses_screen.dart';

/// Вкладка «Тесты»: поиск, фильтр по группам, предпросмотр/прохождение тестов с автопроверкой и конструктор (LRN-TCH-030).
class TestsScreen extends StatefulWidget {
  const TestsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<TestsScreen> createState() => _TestsScreenState();
}

class _TestsScreenState extends State<TestsScreen> {
  String _query = '';
  int? _groupFilterId;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final tests = widget.appState.tests;
    final groups = widget.appState.groups;

    final filtered = tests.where((t) {
      if (_groupFilterId != null && t.groupId != _groupFilterId) return false;
      if (_query.trim().isEmpty) return true;
      return t.title.toLowerCase().contains(_query.trim().toLowerCase());
    }).toList();

    final scored = tests.where((t) => t.avgScorePct != null).toList();
    final avgOverall = scored.isEmpty
        ? '—'
        : '${(scored.fold<int>(0, (sum, t) => sum + t.avgScorePct!) / scored.length).round()}%';
    final totalSubmissions =
        tests.fold<int>(0, (sum, t) => sum + t.submissionsCount);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TestBuilderScreen(appState: widget.appState),
          ),
        ),
        icon: const Icon(Icons.add),
        label: Text(s.createTest),
      ),
      body: RefreshIndicator(
        onRefresh: widget.appState.refreshTeacherWorkspace,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
          children: [
            MyCoursesEntryCard(appState: widget.appState),
            SummaryPanel(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.testsTitle,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: context.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Автопроверка результатов и мгновенная статистика по группам',
                    style: TextStyle(
                      fontSize: 12,
                      color: context.inkSubtle,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: StatKpiTile(
                          icon: Icons.quiz_outlined,
                          value: '${tests.length}',
                          label: 'Тестов',
                        ),
                      ),
                      const SizedBox.shrink(),
                      Expanded(

                        child: StatKpiTile(
                          icon: Icons.insights_outlined,
                          value: avgOverall,
                          label: 'Ср. балл',
                        ),
                      ),
                      const SizedBox.shrink(),
                      Expanded(

                        child: StatKpiTile(
                          icon: Icons.task_alt_outlined,
                          value: '$totalSubmissions',
                          label: 'Сдач',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Поиск теста по названию',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            if (groups.isNotEmpty) ...[
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _groupChip('Все группы', null),
                    ...groups.map(
                      (g) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: _groupChip(g.name, g.id),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              EmptyStateIllustration(
                title: 'Тесты не найдены',
                subtitle: tests.isEmpty
                    ? 'Создайте первый домашний тест с автопроверкой для своей группы.'
                    : 'Попробуйте изменить запрос или выбрать другую группу.',
                actionLabel: s.createTest,
                onAction: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TestBuilderScreen(appState: widget.appState),
                  ),
                ),
              )
            else
              PaginatedSection(
                items: filtered,
                resetKey: '$_groupFilterId|${_query.trim()}',
                itemBuilder: (context, t, _) {
                final matchedGroups = groups.where((g) => g.id == t.groupId);
                final groupName =
                    matchedGroups.isNotEmpty ? matchedGroups.first.name : null;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => TestRunnerScreen(
                            appState: widget.appState,
                            test: t,
                            allowTeacherKeyToggle: true,
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: context.infoBg,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    Icons.quiz_outlined,
                                    color: context.infoFg,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    t.title,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right,
                                  color: context.inkSubtle,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (groupName != null)
                                  _tag(groupName, context.infoBg,
                                      context.infoFg),
                                _tag(
                                  '${t.questions.length} вопр. · ${t.timeLimitMin} мин',
                                  context.altSurface,
                                  context.ink,
                                ),
                                if (t.avgScorePct != null)
                                  _tag(
                                    'Ср. балл: ${t.avgScorePct}% (${t.submissionsCount} сдач)',
                                    context.successBg,
                                    context.successFg,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
              ),
          ],
        ),
      ),
    );
  }

  Widget _groupChip(String label, int? groupId) {
    final cs = Theme.of(context).colorScheme;
    final selected = _groupFilterId == groupId;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? cs.onPrimary : context.ink,
        ),
      ),
      selected: selected,
      selectedColor: cs.primary,
      backgroundColor: cs.surface,
      showCheckmark: false,
      onSelected: (_) => setState(() => _groupFilterId = groupId),
    );
  }

  Widget _tag(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(LiniyaRadii.pill),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

/// Интерактивное прохождение теста с автопроверкой (используется и у преподавателя в предпросмотре, и у ученика).
class TestRunnerScreen extends StatefulWidget {
  const TestRunnerScreen({
    super.key,
    required this.appState,
    required this.test,
    this.allowTeacherKeyToggle = false,
  });

  final AppState appState;
  final TeacherTest test;
  final bool allowTeacherKeyToggle;

  @override
  State<TestRunnerScreen> createState() => _TestRunnerScreenState();
}

class _TestRunnerScreenState extends State<TestRunnerScreen> {
  late List<int?> _selected;
  bool _showKeys = false;
  bool _submitting = false;
  TestAttemptResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    final len = widget.test.questions.length;
    if (!widget.allowTeacherKeyToggle) {
      final existing = widget.appState.testResultFor(widget.test.id);
      if (existing != null) {
        _result = existing;
        _selected = List<int?>.generate(
          len,
          (i) => i < existing.chosenAnswers.length
              ? existing.chosenAnswers[i]
              : null,
        );
        return;
      }
    }
    _selected = List<int?>.filled(len, null);
  }

  Future<void> _submit() async {
    final s = L10n.of(context);
    if (_selected.any((v) => v == null)) {
      setState(() => _error = 'Ответьте на все вопросы перед проверкой');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await widget.appState.submitTestAttempt(
        testId: widget.test.id,
        answers: _selected.map((e) => e ?? 0).toList(),
      );
      if (mounted) {
        setState(() => _result = res);
      }
    } catch (e) {
      if (mounted) setState(() => _error = formatUserError(e, s));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _reset() {
    setState(() {
      _selected = List<int?>.filled(widget.test.questions.length, null);
      _result = null;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final questions = widget.test.questions;
    final answeredCount = _selected.where((v) => v != null).length;
    final progress =
        questions.isEmpty ? 0.0 : answeredCount / questions.length;
    final submissions = widget.test.submissions;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.test.title),
        actions: [
          if (widget.allowTeacherKeyToggle)
            IconButton(
              tooltip: _showKeys ? 'Скрыть ответы' : 'Показать ключи',
              onPressed: () => setState(() => _showKeys = !_showKeys),
              icon: Icon(
                _showKeys
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.allowTeacherKeyToggle && submissions.isNotEmpty) ...[
            Card(
              child: ExpansionTile(
                leading: Icon(
                  Icons.people_alt_outlined,
                  color: context.accent,
                ),
                title: Text(
                  'Результаты учеников (${submissions.length})',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                subtitle: Text(
                  widget.test.avgScorePct != null
                      ? 'Средний балл по группе: ${widget.test.avgScorePct}%'
                      : 'Детализация попыток',
                  style: TextStyle(fontSize: 12, color: context.inkSubtle),
                ),
                children: submissions
                    .map(
                      (sub) => ListTile(
                        dense: true,
                        title: Text(
                          sub.studentName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${sub.correctAnswers}/${sub.totalQuestions} верных · ${sub.submittedAtLabel}',
                          style:
                              TextStyle(fontSize: 12, color: context.inkSubtle),
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: sub.scorePct >= 80
                                ? context.successBg
                                : context.warningBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${sub.scorePct}%',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: sub.scorePct >= 80
                                  ? context.successFg
                                  : context.warningFg,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_result != null) ...[
            Builder(builder: (context) {
              final s = L10n.of(context);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RewardBurstBanner(
                  key: const Key('test-reward-banner'),
                  title: s.rewardQuizGreatTitle,
                  subtitle: s.rewardQuizEarnedLabel(_result!.earnedCoins),
                  badgeLabel: '+${_result!.earnedCoins}',
                ),
              );
            }),
            SummaryPanel(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Результат автопроверки',
                    style: TextStyle(
                      fontSize: 13,
                      color: context.inkSubtle,
                    ),
                  ),
                  const SizedBox(height: 6),
                  AnimatedCounterText(
                    value: _result!.scorePct,
                    formatter: (v) =>
                        '$v% · ${_result!.correctAnswers} из ${_result!.totalQuestions}',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: context.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: context.ink.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '+${_result!.earnedCoins} бонусных баллов',
                          style: TextStyle(
                            color: context.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (_result!.transferredToJournal)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: LiniyaColors.success600
                                .withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_outline,
                                  size: 14, color: Colors.white),
                              SizedBox(width: 4),
                              Text(
                                'Передано в журнал',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (widget.allowTeacherKeyToggle) ...[
              OutlinedButton.icon(
                onPressed: _reset,
                icon: const Icon(Icons.replay),
                label: const Text('Пройти заново'),
              ),
              const SizedBox(height: 14),
            ],
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            'Прогресс: $answeredCount из ${questions.length}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Лимит: ${widget.test.timeLimitMin} мин · ',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.inkSubtle,
                                ),
                              ),
                              Text(
                                '${(progress * 100).round()}%',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: context.successFg,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 7,
                        backgroundColor: context.hairline,
                        color: LiniyaColors.success600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: context.dangerBg,
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: context.dangerFg.withValues(alpha: 0.35)),
              ),
              child: Text(
                _error!,
                style: TextStyle(color: context.dangerFg),
              ),
            ),
          ],
          ...questions.asMap().entries.map((entry) {
            final qIdx = entry.key;
            final q = entry.value;
            final chosen = _selected[qIdx];

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Вопрос ${qIdx + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: context.infoFg,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        q.text,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...q.options.asMap().entries.map((opt) {
                        final optIdx = opt.key;
                        final isChosen = chosen == optIdx;
                        final isKey = optIdx == q.correct;
                        final reveal = _result != null || _showKeys;

                        var bg = context.altSurface;
                        var border = context.hairline;
                        var optTextColor = cs.onSurface;
                        if (reveal && isKey) {
                          bg = context.successBg;
                          border = context.successFg;
                          optTextColor = context.successFg;
                        } else if (reveal && isChosen && !isKey) {
                          bg = context.dangerBg;
                          border = context.dangerFg;
                          optTextColor = context.dangerFg;
                        } else if (isChosen) {
                          bg = context.infoBg;
                          border = cs.primary;
                          optTextColor = context.infoFg;
                        }

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: _result != null
                                ? null
                                : () => setState(() {
                                      _selected[qIdx] = optIdx;
                                      _error = null;
                                    }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: border),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isChosen
                                        ? Icons.check_circle
                                        : Icons.radio_button_unchecked,
                                    size: 19,
                                    color: isChosen
                                        ? optTextColor
                                        : context.inkSubtle,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      opt.value,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        color: optTextColor,
                                      ),
                                    ),
                                  ),
                                  if (reveal && isKey)
                                    Icon(
                                      Icons.verified_outlined,
                                      size: 18,
                                      color: context.successFg,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            );
          }),
          if (_result == null) ...[
            const SizedBox(height: 6),
            ElevatedButton(
              onPressed: _submitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: LiniyaColors.success600,
                foregroundColor: Colors.white,
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Завершить и проверить'),
            ),
          ],
        ],
      ),
    );
  }
}

class _DraftQuestion {
  _DraftQuestion();

  final TextEditingController textCtrl = TextEditingController();
  final List<TextEditingController> optionCtrls = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];
  int correctIndex = 0;

  bool get hasAnyText =>
      textCtrl.text.trim().isNotEmpty ||
      optionCtrls.any((c) => c.text.trim().isNotEmpty);

  void dispose() {
    textCtrl.dispose();
    for (final c in optionCtrls) {
      c.dispose();
    }
  }
}

/// Конструктор домашнего теста с автопроверкой (LRN-TCH-030).
class TestBuilderScreen extends StatefulWidget {
  const TestBuilderScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<TestBuilderScreen> createState() => _TestBuilderScreenState();
}

class _TestBuilderScreenState extends State<TestBuilderScreen> {
  final _titleCtrl = TextEditingController();
  final List<_DraftQuestion> _questions = [_DraftQuestion()];
  int? _selectedGroupId;
  bool _saving = false;
  bool _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.appState.groups.isNotEmpty) {
      _selectedGroupId = widget.appState.groups.first.id;
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    for (final q in _questions) {
      q.dispose();
    }
    super.dispose();
  }

  bool get _hasUnsavedDraft =>
      !_saved &&
      (_titleCtrl.text.trim().isNotEmpty ||
          _questions.any((q) => q.hasAnyText));

  Future<void> _confirmDiscardAndPop() async {
    final s = L10n.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.unsavedChangesTitle),
        content: Text(s.unsavedChangesBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.stay),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: LiniyaColors.red600,
              foregroundColor: Colors.white,
            ),
            child: Text(s.discardAndExit),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() => _saved = true);
      Navigator.of(context).pop();
    }
  }

  Future<void> _submit() async {
    final s = L10n.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final built = _questions.map((q) {
        final opts = q.optionCtrls
            .map((c) => c.text.trim())
            .where((t) => t.isNotEmpty)
            .toList();
        final safeCorrect =
            opts.isEmpty ? 0 : q.correctIndex.clamp(0, opts.length - 1);
        return TestQuestion(
          text: q.textCtrl.text.trim(),
          options: opts,
          correct: safeCorrect,
        );
      }).toList();

      await widget.appState.createTest(
        groupId: _selectedGroupId,
        title: _titleCtrl.text,
        questions: built,
      );
      _saved = true;
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => _error = formatUserError(e, s));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final groups = widget.appState.groups;

    return PopScope(
      canPop: !_hasUnsavedDraft,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _hasUnsavedDraft) {
          _confirmDiscardAndPop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(s.createTest)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.dangerBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: context.dangerFg.withValues(alpha: 0.35)),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: context.dangerFg),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    TextField(
                      controller: _titleCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: s.testTitleField,
                        hintText: 'Проверочный тест по теме 4',
                      ),
                    ),
                    if (groups.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        initialValue: _selectedGroupId,
                        decoration: InputDecoration(labelText: s.tabGroups),
                        items: groups
                            .map((g) => DropdownMenuItem(
                                  value: g.id,
                                  child: Text(g.name),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _selectedGroupId = v),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${s.questionsLabel} (${_questions.length})',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _questions.add(_DraftQuestion())),
                  icon: const Icon(Icons.add),
                  label: Text(s.addQuestion),
                ),
              ],
            ),
            ..._questions.asMap().entries.map((entry) {
              final idx = entry.key;
              final q = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Вопрос ${idx + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: cs.onSurface,
                              ),
                            ),
                            const Spacer(),
                            if (_questions.length > 1)
                              IconButton(
                                onPressed: () {
                                  setState(() {
                                    final removed = _questions.removeAt(idx);
                                    removed.dispose();
                                  });
                                },
                                icon: Icon(
                                  Icons.delete_outline,
                                  color: context.dangerFg,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: q.textCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Текст вопроса',
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Варианты (нажмите на кружок, чтобы отметить верный):',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.inkSubtle,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...q.optionCtrls.asMap().entries.map((optEntry) {
                          final optIdx = optEntry.key;
                          final isCorrect = q.correctIndex == optIdx;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () =>
                                      setState(() => q.correctIndex = optIdx),
                                  child: Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isCorrect
                                          ? LiniyaColors.success600
                                          : context.altSurface,
                                      border: Border.all(
                                        color: isCorrect
                                            ? LiniyaColors.success600
                                            : context.hairline,
                                      ),
                                    ),
                                    child: Icon(
                                      isCorrect
                                          ? Icons.check
                                          : Icons.circle_outlined,
                                      size: 16,
                                      color: isCorrect
                                          ? Colors.white
                                          : context.inkSubtle,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: optEntry.value,
                                    onChanged: (_) => setState(() {}),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      hintText: 'Вариант ${optIdx + 1}',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        if (q.optionCtrls.length < 5)
                          TextButton.icon(
                            onPressed: () => setState(
                              () => q.optionCtrls.add(TextEditingController()),
                            ),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Добавить вариант'),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: cs.onPrimary,
                      ),
                    )
                  : Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}
