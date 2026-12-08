import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/gamification/lesson_path_logic.dart';
import '../../core/grading/quiz_models.dart';
import '../../data/models/course_models.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/material_content_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../teacher/materials_item_tile.dart' show contentIcon;
import '../teacher/tests_screen.dart';

/// Обрабатывает нажатие ученика на узел «Пути уроков».
Future<void> handleStudentPathNodeTap(
  BuildContext context,
  AppState appState,
  PathNode node,
) async {
  final s = L10n.of(context);
  if (node.isLocked) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s.pathLockedByHint(node.lockedByTitle ?? ''))),
    );
    return;
  }

  final item = node.item;
  switch (item.kind) {
    case ContentKind.material:
      await _showMaterialStepSheet(context, appState, node);
    case ContentKind.assignment:
      await _showAssignmentStepSheet(context, appState, node);
    case ContentKind.quiz:
      await _openQuizStep(context, appState, node);
  }
}

Future<void> _showMaterialStepSheet(
  BuildContext context,
  AppState appState,
  PathNode node,
) async {
  final item = node.item;
  final detailFuture = appState.loadStudentMaterialDetail(item.id);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final s = L10n.of(ctx);
      final cs = Theme.of(ctx).colorScheme;
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: FutureBuilder<MaterialDetail?>(
            future: detailFuture,
            builder: (_, snap) {
              final detail = snap.data;
              final body = detail?.content.body.trim() ?? '';
              final desc = detail?.content.description.trim() ?? '';
              final attachments = detail?.content.attachments ?? const [];
              final done = appState.completedPathItemIds.contains(item.id);

              return ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.78,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: ctx.infoBg,
                            child: Icon(
                              contentIcon(item),
                              color: ctx.infoFg,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: cs.onSurface,
                                  ),
                                ),
                                Text(
                                  '${node.topicTitle} · ${s.kindLabel(item.kind)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: ctx.inkSubtle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (snap.connectionState == ConnectionState.waiting)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else ...[
                        if (desc.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              desc,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                        if (body.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: ctx.altSurface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: ctx.hairline),
                            ),
                            child: Text(
                              body,
                              style:
                                  TextStyle(fontSize: 13, color: cs.onSurface),
                            ),
                          )
                        else if (item.url.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: ctx.altSurface,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.link, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    item.url,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        for (final att in attachments)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Row(
                              children: [
                                const Icon(Icons.attach_file, size: 16),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    att.name,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: ctx.inkSubtle,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      const SizedBox(height: 16),
                      if (done)
                        OutlinedButton.icon(
                          key: const Key('path-sheet-already-done'),
                          onPressed: () => Navigator.pop(ctx),
                          icon: Icon(Icons.check_circle_outline,
                              color: ctx.successFg),
                          label: Text(s.pathNodeDoneLabel),
                        )
                      else
                        ElevatedButton.icon(
                          key: const Key('path-complete-material-btn'),
                          onPressed: () async {
                            final added =
                                await appState.completePathNode(item);
                            if (!ctx.mounted) return;
                            Navigator.pop(ctx);
                            if (added && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Row(
                                    children: [
                                      const CheckPop(
                                        size: 20,
                                        color: LiniyaColors.darkSuccessFg,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          s.pathNodeCompletedXp(node.xpReward),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.check_rounded),
                          label: Text(s.pathMarkMaterialDone(node.xpReward)),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

Future<void> _showAssignmentStepSheet(
  BuildContext context,
  AppState appState,
  PathNode node,
) async {
  final item = node.item;
  final controller = TextEditingController();
  final alreadyDone = appState.completedPathItemIds.contains(item.id);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final s = L10n.of(ctx);
      final cs = Theme.of(ctx).colorScheme;
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: ctx.infoBg,
                      child: Icon(
                        Icons.assignment_rounded,
                        color: ctx.infoFg,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: cs.onSurface,
                            ),
                          ),
                          Text(
                            '${node.topicTitle} · ${s.maxPointsLabel}: ${item.maxPoints}',
                            style:
                                TextStyle(fontSize: 12, color: ctx.inkSubtle),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (item.text.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: ctx.altSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: ctx.hairline),
                    ),
                    child: Text(
                      item.text,
                      style: TextStyle(fontSize: 13, color: cs.onSurface),
                    ),
                  ),
                if (item.dueAt != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    s.dueOn(s.formatDate(item.dueAt!)),
                    style: TextStyle(fontSize: 12, color: ctx.inkSubtle),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  key: const Key('path-assignment-input'),
                  controller: controller,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: s.pathAnswerHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  key: const Key('path-submit-assignment-btn'),
                  onPressed: () async {
                    final added = await appState.completePathNode(item);
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Row(
                            children: [
                              const CheckPop(
                                size: 20,
                                color: LiniyaColors.darkSuccessFg,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  added
                                      ? s.pathNodeCompletedXp(node.xpReward)
                                      : s.pathNodeDoneLabel,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    alreadyDone
                        ? s.pathNodeDoneLabel
                        : s.pathSubmitAssignment(node.xpReward),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  controller.dispose();
}

Future<void> _openQuizStep(
  BuildContext context,
  AppState appState,
  PathNode node,
) async {
  final s = L10n.of(context);
  final quizId = node.item.quizId;
  if (quizId == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s.pathQuizNotFound)),
    );
    return;
  }

  TeacherTest? teacherTest;
  for (final t in appState.tests) {
    if (t.id == quizId) {
      teacherTest = t;
      break;
    }
  }
  if (teacherTest != null) {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TestRunnerScreen(
          appState: appState,
          test: teacherTest!,
          allowTeacherKeyToggle: false,
        ),
      ),
    );
    return;
  }

  final courseTest = await appState.findCourseTestForPathItem(quizId);
  if (!context.mounted) return;
  if (courseTest != null) {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _StudentCourseQuizScreen(
          appState: appState,
          pathItem: node.item,
          test: courseTest,
        ),
      ),
    );
    return;
  }

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(s.pathQuizNotFound)),
  );
}

/// Экран прохождения [CourseTest] внутри «Пути уроков» ученика.
class _StudentCourseQuizScreen extends StatefulWidget {
  const _StudentCourseQuizScreen({
    required this.appState,
    required this.pathItem,
    required this.test,
  });

  final AppState appState;
  final ContentItem pathItem;
  final CourseTest test;

  @override
  State<_StudentCourseQuizScreen> createState() =>
      _StudentCourseQuizScreenState();
}

class _StudentCourseQuizScreenState extends State<_StudentCourseQuizScreen> {
  late final List<int?> _single;
  late final List<Set<int>> _multi;
  late final List<bool?> _bools;
  late final List<TextEditingController> _texts;
  bool _submitting = false;
  QuizScore? _score;
  String? _error;

  @override
  void initState() {
    super.initState();
    final len = widget.test.questions.length;
    _single = List<int?>.filled(len, null);
    _multi = List<Set<int>>.generate(len, (_) => <int>{});
    _bools = List<bool?>.filled(len, null);
    _texts = List<TextEditingController>.generate(
      len,
      (_) => TextEditingController(),
    );
    _score = widget.appState.courseQuizScoreFor(widget.test.id);
  }

  @override
  void dispose() {
    for (final c in _texts) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final qs = widget.test.questions;
    final answers = <QuizAnswer>[];
    for (var i = 0; i < qs.length; i++) {
      final q = qs[i];
      switch (q.type) {
        case QuizQuestionType.single:
          if (_single[i] == null) {
            setState(() => _error = 'Ответьте на все вопросы перед проверкой');
            return;
          }
          answers.add(QuizAnswer(selected: [_single[i]!]));
        case QuizQuestionType.multiple:
          if (_multi[i].isEmpty) {
            setState(() => _error = 'Ответьте на все вопросы перед проверкой');
            return;
          }
          answers.add(QuizAnswer(selected: _multi[i].toList()..sort()));
        case QuizQuestionType.trueFalse:
          if (_bools[i] == null) {
            setState(() => _error = 'Ответьте на все вопросы перед проверкой');
            return;
          }
          answers.add(QuizAnswer(boolValue: _bools[i]));
        case QuizQuestionType.shortAnswer:
        case QuizQuestionType.essay:
          final txt = _texts[i].text.trim();
          if (txt.isEmpty) {
            setState(() => _error = 'Ответьте на все вопросы перед проверкой');
            return;
          }
          answers.add(QuizAnswer(text: txt));
        case QuizQuestionType.matching:
          answers.add(QuizAnswer.empty);
      }
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final score = await widget.appState.submitPathCourseQuiz(
        pathItem: widget.pathItem,
        test: widget.test,
        answers: answers,
      );
      if (mounted) {
        setState(() {
          _score = score;
          _submitting = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final qs = widget.test.questions;

    return Scaffold(
      appBar: AppBar(title: Text(widget.test.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_score != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: RewardBurstBanner(
                key: const Key('course-quiz-reward-banner'),
                title: s.tr3(
                  'Результат: ${_score!.percent}%',
                  'Натиҷа: ${_score!.percent}%',
                  'Score: ${_score!.percent}%',
                ),
                subtitle: s.pathNodeDoneLabel,
                badgeLabel: _score!.percent >= 80
                    ? '+25 XP'
                    : (_score!.percent >= 50 ? '+15 XP' : '+10 XP'),
                icon: Icons.check_rounded,
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                _error!,
                style: TextStyle(color: context.dangerFg),
              ),
            ),
          for (var i = 0; i < qs.length; i++) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}. ${qs[i].text}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (qs[i].type == QuizQuestionType.single)
                      for (var oi = 0; oi < qs[i].options.length; oi++)
                        RadioListTile<int>(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: oi,
                          groupValue: _single[i],
                          title: Text(qs[i].options[oi]),
                          onChanged: _score != null
                              ? null
                              : (v) => setState(() => _single[i] = v),
                        )
                    else if (qs[i].type == QuizQuestionType.multiple)
                      for (var oi = 0; oi < qs[i].options.length; oi++)
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: _multi[i].contains(oi),
                          title: Text(qs[i].options[oi]),
                          onChanged: _score != null
                              ? null
                              : (v) => setState(() {
                                    if (v == true) {
                                      _multi[i].add(oi);
                                    } else {
                                      _multi[i].remove(oi);
                                    }
                                  }),
                        )
                    else if (qs[i].type == QuizQuestionType.trueFalse)
                      Row(
                        children: [
                          ChoiceChip(
                            label: Text(s.tr3('Верно', 'Дуруст', 'True')),
                            selected: _bools[i] == true,
                            onSelected: _score != null
                                ? null
                                : (_) => setState(() => _bools[i] = true),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: Text(s.tr3('Неверно', 'Нодуруст', 'False')),
                            selected: _bools[i] == false,
                            onSelected: _score != null
                                ? null
                                : (_) => setState(() => _bools[i] = false),
                          ),
                        ],
                      )
                    else
                      TextField(
                        controller: _texts[i],
                        enabled: _score == null,
                        minLines:
                            qs[i].type == QuizQuestionType.essay ? 2 : 1,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText: s.pathAnswerHint,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 6),
          if (_score == null)
            ElevatedButton(
              key: const Key('course-quiz-submit-btn'),
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(s.tr3('Завершить тест', 'Анҷоми санҷиш', 'Submit')),
            )
          else
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.close),
            ),
        ],
      ),
    );
  }
}
