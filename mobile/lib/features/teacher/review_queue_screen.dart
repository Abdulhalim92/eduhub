import 'package:flutter/material.dart';

import '../../app/design/paginated_list.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../core/grading/quiz_grader.dart';
import '../../core/grading/quiz_models.dart';
import '../../data/models/course_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'assignment_review_section.dart';

/// Очередь ручной проверки: развёрнутые ответы и вопросы, которые преподаватель оставил себе.
/// Оценка — целое число баллов 0..максимум вопроса; пока есть неоценённые вопросы, результат ученика
/// остаётся «ожидает проверки». Автоматически проверенная часть показана отдельно.
class ReviewQueueScreen extends StatefulWidget {
  const ReviewQueueScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<ReviewQueueScreen> createState() => _ReviewQueueScreenState();
}

class _ReviewQueueScreenState extends State<ReviewQueueScreen> {
  List<ReviewItem> _items = const [];
  bool _loading = true;
  bool _notAvailable = false;
  Object? _error;
  int _tick = 0; // перезагрузка секции заданий при pull-to-refresh

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _tick++;
    });
    try {
      final r = await widget.appState.listPendingReviews();
      if (mounted) setState(() => _items = r);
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

  Future<void> _grade(ReviewItem item, int q, int points) async {
    final s = L10n.of(context);
    try {
      await widget.appState.gradeManualAnswer(
        submissionId: item.submission.id,
        questionIndex: q,
        points: points,
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.reviewQueueTitle)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Сдачи заданий (раздел «Материалы»); тесты — ниже.
            AssignmentReviewSection(
                key: ValueKey('asg-section-$_tick'), appState: widget.appState),
            if (_loading && _items.isEmpty && !_notAvailable)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_notAvailable)
              EmptyStateIllustration(
                  title: s.reviewQueueTitle, subtitle: s.featureNotAvailable)
            else if (_error != null)
              Column(children: [
                Text(formatUserError(_error!, s),
                    style: TextStyle(color: context.dangerFg)),
                TextButton(onPressed: _load, child: Text(s.retry)),
              ])
            else if (_items.isEmpty)
              EmptyStateIllustration(
                  title: s.reviewQueueEmpty, subtitle: s.reviewQueueEmptyHint)
            else
              PaginatedSection<ReviewItem>(
                items: _items,
                itemBuilder: (context, item, _) => _itemCard(s, item),
              ),
          ],
        ),
      ),
    );
  }

  Widget _itemCard(AppStrings s, ReviewItem item) {
    final sub = item.submission;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        initiallyExpanded: true,
        title: Text(sub.studentName,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
            '${item.courseTitle} · ${item.test.title}\n${s.formatDateTime(sub.submittedAt)} · ${s.pendingCount(item.pendingQuestions.length)}'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.autoPartScore(item.score.earned ~/ kScoreUnit,
                item.score.max ~/ kScoreUnit),
            style: TextStyle(fontSize: 12, color: context.inkSubtle),
          ),
          const SizedBox(height: 6),
          for (final qi in item.pendingQuestions) ..._questionReview(s, item, qi),
        ],
      ),
    );
  }

  List<Widget> _questionReview(AppStrings s, ReviewItem item, int qi) {
    final q = item.test.questions[qi];
    final a = qi < item.submission.answers.length
        ? item.submission.answers[qi]
        : QuizAnswer.empty;
    return [
      const Divider(height: 20),
      Text('${qi + 1}. ${q.text}',
          style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: context.altSurface,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(_answerText(s, q, a),
            style: TextStyle(color: context.ink)),
      ),
      const SizedBox(height: 8),
      Text(s.gradeOutOf(q.points),
          style: TextStyle(fontSize: 12, color: context.inkSubtle)),
      Wrap(
        spacing: 6,
        children: [
          for (var p = 0; p <= q.points; p++)
            ActionChip(
              key: ValueKey('grade-${item.submission.id}-$qi-$p'),
              label: Text('$p'),
              onPressed: () => _grade(item, qi, p),
            ),
        ],
      ),
    ];
  }

  String _answerText(AppStrings s, QuizQuestion q, QuizAnswer a) {
    switch (q.type) {
      case QuizQuestionType.single:
      case QuizQuestionType.multiple:
        return a.selected
            .where((i) => i >= 0 && i < q.options.length)
            .map((i) => q.options[i])
            .join(', ');
      case QuizQuestionType.trueFalse:
        return a.boolValue == null
            ? ''
            : (a.boolValue! ? s.answerTrue : s.answerFalse);
      case QuizQuestionType.matching:
        return [
          for (final e in a.matches.entries)
            if (e.key < q.pairs.length && e.value < q.pairs.length)
              '${q.pairs[e.key].left} → ${q.pairs[e.value].right}',
        ].join('; ');
      case QuizQuestionType.shortAnswer:
      case QuizQuestionType.essay:
        return a.text;
    }
  }
}
