import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/grading/quiz_grader.dart';
import '../../core/grading/quiz_models.dart';
import '../../data/models/course_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'materials_edu_style.dart';
import 'materials_form_screen.dart';

/// Подпись типа вопроса.
String quizTypeLabel(AppStrings s, QuizQuestionType t) => switch (t) {
      QuizQuestionType.single => s.qtSingle,
      QuizQuestionType.multiple => s.qtMultiple,
      QuizQuestionType.trueFalse => s.qtTrueFalse,
      QuizQuestionType.matching => s.qtMatching,
      QuizQuestionType.shortAnswer => s.qtShort,
      QuizQuestionType.essay => s.qtEssay,
    };

/// Черновик вопроса в конструкторе: контроллеры живут, пока открыт экран.
class _QDraft {
  _QDraft(this.type) {
    if (type == QuizQuestionType.single || type == QuizQuestionType.multiple) {
      options.addAll([TextEditingController(), TextEditingController()]);
    }
    if (type == QuizQuestionType.matching) {
      pairs.addAll([
        (TextEditingController(), TextEditingController()),
        (TextEditingController(), TextEditingController()),
      ]);
    }
  }

  final QuizQuestionType type;
  final text = TextEditingController();
  final points = TextEditingController(text: '1');
  final options = <TextEditingController>[];
  final correct = <int>{};
  bool? correctBool;
  final pairs = <(TextEditingController, TextEditingController)>[];
  final accepted = TextEditingController();
  bool keywordMode = false;
  bool manualReview = false;

  QuizQuestion build() {
    final pts = int.tryParse(points.text.trim()) ?? 0;
    switch (type) {
      case QuizQuestionType.single:
      case QuizQuestionType.multiple:
        return QuizQuestion(
          type: type,
          text: text.text,
          options: options.map((c) => c.text.trim()).toList(),
          correctIndexes: (correct.toList()..sort()),
          points: pts,
          manualReview: manualReview,
        );
      case QuizQuestionType.trueFalse:
        return QuizQuestion(
          type: type,
          text: text.text,
          correctBool: correctBool,
          points: pts,
          manualReview: manualReview,
        );
      case QuizQuestionType.matching:
        return QuizQuestion(
          type: type,
          text: text.text,
          pairs: [for (final p in pairs) MatchPair(p.$1.text.trim(), p.$2.text.trim())],
          points: pts,
          manualReview: manualReview,
        );
      case QuizQuestionType.shortAnswer:
        return QuizQuestion(
          type: type,
          text: text.text,
          acceptedAnswers: accepted.text
              .split('\n')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList(),
          keywordMode: keywordMode,
          points: pts,
          manualReview: manualReview,
        );
      case QuizQuestionType.essay:
        return QuizQuestion(type: type, text: text.text, points: pts);
    }
  }

  void dispose() {
    text.dispose();
    points.dispose();
    accepted.dispose();
    for (final c in options) {
      c.dispose();
    }
    for (final p in pairs) {
      p.$1.dispose();
      p.$2.dispose();
    }
  }
}

/// Конструктор теста курса: закрытые типы вопросов с автопроверкой и «ручные» вопросы.
/// ИИ не используется: автопроверка только по правилам (`core/grading/quiz_grader.dart`).
class QuizBuilderScreen extends StatefulWidget {
  const QuizBuilderScreen(
      {super.key, required this.appState, required this.course});

  final AppState appState;
  final Course course;

  @override
  State<QuizBuilderScreen> createState() => _QuizBuilderScreenState();
}

class _QuizBuilderScreenState extends State<QuizBuilderScreen> {
  final _title = TextEditingController();
  GradingMode _mode = GradingMode.auto;
  final _drafts = <_QDraft>[];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    for (final d in _drafts) {
      d.dispose();
    }
    super.dispose();
  }

  Future<void> _addQuestion() async {
    final s = L10n.of(context);
    final type = await showModalBottomSheet<QuizQuestionType>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in QuizQuestionType.values)
              if (!(t == QuizQuestionType.essay && _mode == GradingMode.auto))
                ListTile(
                  title: Text(quizTypeLabel(s, t)),
                  onTap: () => Navigator.pop(ctx, t),
                ),
          ],
        ),
      ),
    );
    if (type != null) setState(() => _drafts.add(_QDraft(type)));
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    final questions = _drafts.map((d) => d.build()).toList();
    final issues = validateQuiz(_mode, questions);
    if (issues.isNotEmpty) {
      setState(() => _error = s.quizIssueText(issues.first));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.appState.createCourseTest(
        courseId: widget.course.id,
        title: _title.text,
        mode: _mode,
        questions: questions,
      );
      if (mounted) Navigator.pop(context, true);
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
    return MaterialsFormScreen(
      title: s.createTest,
      subtitle: widget.course.title,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      actions: [
        LiniyaButton(
          key: const Key('quiz-save'),
          label: s.saveTest,
          icon: Icons.check,
          expanded: true,
          loading: _saving,
          onPressed: _save,
        ),
      ],
      children: [
        MaterialsFieldLabel(s.testTitleLabel),
        TextField(
          key: const Key('quiz-title'),
          controller: _title,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            EduBadge(
              text: s.matQuizAutoGrade,
              icon: Icons.bolt_outlined,
              backgroundColor: context.successBg,
              foregroundColor: context.successFg,
            ),
            EduBadge(
              text: s.matQuizScoreToJournal,
              icon: Icons.menu_book_outlined,
              backgroundColor: context.infoBg,
              foregroundColor: context.infoFg,
            ),
          ],
        ),
        const SizedBox(height: 12),
        MaterialsFieldLabel(s.gradingModeLabel),
        SegmentedButton<GradingMode>(
          segments: [
            ButtonSegment(value: GradingMode.auto, label: Text(s.gradingAuto)),
            ButtonSegment(
                value: GradingMode.manual, label: Text(s.gradingManual)),
            ButtonSegment(
                value: GradingMode.mixed, label: Text(s.gradingMixed)),
          ],
          selected: {_mode},
          onSelectionChanged: (v) => setState(() => _mode = v.first),
        ),
        const SizedBox(height: 6),
        Text(s.gradingModeHint(_mode),
            style: TextStyle(fontSize: 12, color: context.inkSubtle)),
        const SizedBox(height: 12),
        for (var i = 0; i < _drafts.length; i++) _questionCard(s, i),
        OutlinedButton.icon(
          key: const Key('quiz-add-question'),
          onPressed: _addQuestion,
          icon: const Icon(Icons.add),
          label: Text(s.addQuizQuestion),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: TextStyle(color: context.dangerFg)),
        ],
      ],
    );
  }

  Widget _questionCard(AppStrings s, int i) {
    final d = _drafts[i];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: EduStyle.cardDecoration(context),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(quizTypeLabel(s, d.type),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  tooltip: s.deleteLabel,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() {
                    _drafts.removeAt(i).dispose();
                  }),
                ),
              ],
            ),
            TextField(
              controller: d.text,
              decoration: InputDecoration(labelText: s.questionTextLabel),
            ),
            const SizedBox(height: 8),
            ..._typeFields(s, d),
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: d.points,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: s.pointsLabel),
                  ),
                ),
                const SizedBox(width: 12),
                if (_mode == GradingMode.mixed &&
                    d.type != QuizQuestionType.essay)
                  Expanded(
                    child: SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.manualReviewSwitch),
                      value: d.manualReview,
                      onChanged: (v) => setState(() => d.manualReview = v),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _typeFields(AppStrings s, _QDraft d) {
    switch (d.type) {
      case QuizQuestionType.single:
      case QuizQuestionType.multiple:
        final multi = d.type == QuizQuestionType.multiple;
        return [
          for (var k = 0; k < d.options.length; k++)
            Row(
              children: [
                if (multi)
                  Checkbox(
                    value: d.correct.contains(k),
                    onChanged: (v) => setState(
                        () => v == true ? d.correct.add(k) : d.correct.remove(k)),
                  )
                else
                  IconButton(
                    icon: Icon(d.correct.contains(k)
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off),
                    onPressed: () => setState(() {
                      d.correct
                        ..clear()
                        ..add(k);
                    }),
                  ),
                Expanded(
                  child: TextField(
                    controller: d.options[k],
                    decoration:
                        InputDecoration(labelText: s.optionLabel(k + 1)),
                  ),
                ),
              ],
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  setState(() => d.options.add(TextEditingController())),
              icon: const Icon(Icons.add),
              label: Text(s.addOption),
            ),
          ),
          Text(multi ? s.multipleHint : s.singleHint,
              style:
                  TextStyle(fontSize: 12, color: context.inkSubtle)),
        ];
      case QuizQuestionType.trueFalse:
        return [
          SegmentedButton<bool>(
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(value: true, label: Text(s.answerTrue)),
              ButtonSegment(value: false, label: Text(s.answerFalse)),
            ],
            selected: d.correctBool == null ? {} : {d.correctBool!},
            onSelectionChanged: (v) =>
                setState(() => d.correctBool = v.isEmpty ? null : v.first),
          ),
        ];
      case QuizQuestionType.matching:
        return [
          for (var k = 0; k < d.pairs.length; k++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: d.pairs[k].$1,
                      decoration: InputDecoration(labelText: s.pairLeftLabel),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(Icons.arrow_right_alt),
                  ),
                  Expanded(
                    child: TextField(
                      controller: d.pairs[k].$2,
                      decoration: InputDecoration(labelText: s.pairRightLabel),
                    ),
                  ),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() =>
                  d.pairs.add((TextEditingController(), TextEditingController()))),
              icon: const Icon(Icons.add),
              label: Text(s.addPair),
            ),
          ),
        ];
      case QuizQuestionType.shortAnswer:
        return [
          TextField(
            controller: d.accepted,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: s.acceptedAnswersLabel,
              helperText: s.acceptedAnswersHint,
            ),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(s.keywordModeSwitch),
            subtitle: Text(s.keywordModeHint),
            value: d.keywordMode,
            onChanged: (v) => setState(() => d.keywordMode = v),
          ),
        ];
      case QuizQuestionType.essay:
        return [
          Text(s.essayHint,
              style:
                  TextStyle(fontSize: 12, color: context.inkSubtle)),
        ];
    }
  }
}
