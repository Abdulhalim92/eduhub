import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Вкладка «Тесты»: просмотр тестов с автопроверкой и конструктор новых тестов (LRN-TCH-030).
class TestsScreen extends StatelessWidget {
  const TestsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final tests = appState.tests;
    final groups = appState.groups;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => TestBuilderScreen(appState: appState),
          ),
        ),
        backgroundColor: LiniyaColors.brand,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(s.createTest),
      ),
      body: RefreshIndicator(
        onRefresh: appState.refreshTeacherWorkspace,
        child: tests.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: const [
                  SizedBox(height: 60),
                  Center(
                    child: Text(
                      'Тестов пока нет. Создайте первый тест с автопроверкой.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: LiniyaColors.slate500),
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                itemCount: tests.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (ctx, i) {
                  final t = tests[i];
                  final matchedGroups = groups.where((g) => g.id == t.groupId);
                  final groupName =
                      matchedGroups.isNotEmpty ? matchedGroups.first.name : null;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: LiniyaColors.heading,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (groupName != null)
                                _tag(groupName, LiniyaColors.brandSubtle,
                                    LiniyaColors.brandDark),
                              _tag(
                                '${t.questions.length} вопр.',
                                LiniyaColors.slate100,
                                LiniyaColors.slate700,
                              ),
                              if (t.avgScorePct != null)
                                _tag(
                                  'Ср. балл: ${t.avgScorePct}% (${t.submissionsCount} сдач)',
                                  LiniyaColors.emerald50,
                                  LiniyaColors.emerald800,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _tag(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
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

class _DraftQuestion {
  _DraftQuestion();

  final TextEditingController textCtrl = TextEditingController();
  final List<TextEditingController> optionCtrls = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];
  int correctIndex = 0;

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

  Future<void> _submit() async {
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
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final groups = widget.appState.groups;

    return Scaffold(
      appBar: AppBar(title: Text(s.createTest)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: LiniyaColors.red50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LiniyaColors.red200),
              ),
              child: Text(
                _error!,
                style: const TextStyle(color: LiniyaColors.red700),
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
                    decoration: InputDecoration(
                      labelText: s.testTitleField,
                      hintText: 'Проверочный тест по теме 4',
                    ),
                  ),
                  if (groups.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: _selectedGroupId,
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
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: LiniyaColors.heading,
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
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: LiniyaColors.heading,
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
                              icon: const Icon(
                                Icons.delete_outline,
                                color: LiniyaColors.red600,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: q.textCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Текст вопроса',
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Варианты (отметьте правильный):',
                        style: TextStyle(
                          fontSize: 12,
                          color: LiniyaColors.slate500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...q.optionCtrls.asMap().entries.map((optEntry) {
                        final optIdx = optEntry.key;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Radio<int>(
                                value: optIdx,
                                groupValue: q.correctIndex,
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => q.correctIndex = v);
                                  }
                                },
                              ),
                              Expanded(
                                child: TextField(
                                  controller: optEntry.value,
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
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(s.save),
          ),
        ],
      ),
    );
  }
}
