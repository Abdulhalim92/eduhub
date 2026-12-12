import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'materials_edu_style.dart';

class _MatTypeSpec {
  const _MatTypeSpec(this.type, this.label, this.icon, this.placeholder);
  final MaterialUiType type;
  final String label;
  final IconData icon;
  final String placeholder;
}

const List<_MatTypeSpec> _kMatTypes = [
  _MatTypeSpec(MaterialUiType.note, 'Конспект', Icons.description_outlined,
      'Конспект: словари'),
  _MatTypeSpec(MaterialUiType.video, 'Видео', Icons.play_circle_outline,
      'Видео: словари за 10 минут'),
  _MatTypeSpec(MaterialUiType.homework, 'Домашнее задание',
      Icons.assignment_outlined, 'Домашнее: 10 задач'),
  _MatTypeSpec(
      MaterialUiType.quiz, 'Тест', Icons.quiz_outlined, 'Словари: итоговый тест'),
  _MatTypeSpec(MaterialUiType.practice, 'Практика на уроке', Icons.edit_note,
      'Практика: разбор задач'),
  _MatTypeSpec(MaterialUiType.pdf, 'PDF-документ',
      Icons.picture_as_pdf_outlined, 'Учебник: тема урока'),
  _MatTypeSpec(MaterialUiType.slides, 'Презентация', Icons.slideshow_outlined,
      'Презентация: тема урока'),
  _MatTypeSpec(MaterialUiType.audio, 'Аудио', Icons.headphones_outlined,
      'Аудио: диалог'),
  _MatTypeSpec(
      MaterialUiType.link, 'Ссылка', Icons.link, 'Справочник по теме'),
];

/// Двухшаговый конструктор «Добавить материал» (9 типов) по прототипу:
/// работает как для урока в группе ([topic]), так и для урока курса ([course], [sectionId], [lesson]).
/// Возвращает `true`, если элемент был успешно добавлен.
Future<bool?> showAddMaterialSheet(
  BuildContext context,
  AppState app, {
  Topic? topic,
  Course? course,
  String? sectionId,
  CourseLesson? lesson,
}) {
  assert(
    topic != null || (course != null && sectionId != null && lesson != null),
    'Specify either topic or (course, sectionId, lesson)',
  );
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _AddMaterialSheet(
      app: app,
      topic: topic,
      course: course,
      sectionId: sectionId,
      lesson: lesson,
    ),
  );
}

class _AddMaterialSheet extends StatefulWidget {
  const _AddMaterialSheet({
    required this.app,
    this.topic,
    this.course,
    this.sectionId,
    this.lesson,
  });

  final AppState app;
  final Topic? topic;
  final Course? course;
  final String? sectionId;
  final CourseLesson? lesson;

  @override
  State<_AddMaterialSheet> createState() => _AddMaterialSheetState();
}

class _AddMaterialSheetState extends State<_AddMaterialSheet> {
  MaterialUiType? _selected;
  QuizSelectionMode _quizMode = QuizSelectionMode.fixed;

  final _title = TextEditingController();
  final _text = TextEditingController();
  final _url = TextEditingController();
  final _dur = TextEditingController(text: '10');
  final _bank = TextEditingController(text: '20');

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    _url.dispose();
    _dur.dispose();
    _bank.dispose();
    super.dispose();
  }

  String get _whereSubtitle {
    final t = widget.topic;
    if (t != null) return 'Урок «${t.title}» · ${t.groupName}';
    return 'Курс «${widget.course!.title}» · урок «${widget.lesson!.title}»';
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    final type = _selected;
    if (type == null) return;
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Укажите название');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });

    final durMin = int.tryParse(_dur.text.trim()) ?? 10;
    final bankCount = (int.tryParse(_bank.text.trim()) ?? 20).clamp(1, 200);
    final urlText = _url.text.trim();
    final bodyText = _text.text.trim();

    final metaLabel = switch (type) {
      MaterialUiType.note => 'Конспект',
      MaterialUiType.video => 'Видео · $durMin мин',
      MaterialUiType.homework => 'Домашнее задание',
      MaterialUiType.practice => 'Практика на уроке',
      MaterialUiType.pdf => 'PDF · 1,0 МБ',
      MaterialUiType.slides => 'Презентация · 10 слайдов',
      MaterialUiType.audio => 'Аудио · 4 мин',
      MaterialUiType.link => 'Ссылка',
      MaterialUiType.quiz => 'Итоговый тест',
    };

    try {
      final topic = widget.topic;
      if (topic != null) {
        final item = switch (type) {
          MaterialUiType.note => ContentItem(
              id: 0,
              topicId: topic.id,
              kind: ContentKind.material,
              title: title,
              status: PublishStatus.published,
              format: MaterialFormat.note,
              url: bodyText,
              text: bodyText,
              isOwn: true,
              durOrSize: metaLabel,
              uiType: type,
            ),
          MaterialUiType.video => ContentItem(
              id: 0,
              topicId: topic.id,
              kind: ContentKind.material,
              title: title,
              status: PublishStatus.published,
              format: MaterialFormat.video,
              url: urlText.isEmpty ? 'https://example.org/video' : urlText,
              isOwn: true,
              durOrSize: metaLabel,
              uiType: type,
            ),
          MaterialUiType.link => ContentItem(
              id: 0,
              topicId: topic.id,
              kind: ContentKind.material,
              title: title,
              status: PublishStatus.published,
              format: MaterialFormat.link,
              url: urlText.isEmpty ? 'https://example.org/resource' : urlText,
              isOwn: true,
              durOrSize: metaLabel,
              uiType: type,
            ),
          MaterialUiType.pdf ||
          MaterialUiType.slides ||
          MaterialUiType.audio =>
            ContentItem(
              id: 0,
              topicId: topic.id,
              kind: ContentKind.material,
              title: title,
              status: PublishStatus.published,
              format: switch (type) {
                MaterialUiType.pdf => MaterialFormat.pdf,
                MaterialUiType.slides => MaterialFormat.slides,
                _ => MaterialFormat.audio,
              },
              url: switch (type) {
                MaterialUiType.pdf => 'material.pdf',
                MaterialUiType.slides => 'slides.pptx',
                _ => 'audio.mp3',
              },
              isOwn: true,
              durOrSize: metaLabel,
              uiType: type,
            ),
          MaterialUiType.homework || MaterialUiType.practice => ContentItem(
              id: 0,
              topicId: topic.id,
              kind: ContentKind.assignment,
              title: title,
              status: PublishStatus.published,
              assignmentKind: type == MaterialUiType.practice
                  ? AssignmentKind.practice
                  : AssignmentKind.homework,
              text: bodyText.isEmpty ? title : bodyText,
              maxPoints: type == MaterialUiType.practice ? 5 : 10,
              isOwn: true,
              durOrSize: metaLabel,
              uiType: type,
            ),
          MaterialUiType.quiz => ContentItem(
              id: 0,
              topicId: topic.id,
              kind: ContentKind.quiz,
              title: title,
              quizTitle: title,
              status: PublishStatus.published,
              isOwn: true,
              quizConfig: const QuizGroupConfig(
                openDate: '',
                closeDate: '',
                attempts: 2,
                passPct: 60,
              ),
              durOrSize: metaLabel,
              uiType: type,
            ),
        };
        await widget.app.materials.saveItem(item);
      } else {
        final c = widget.course!;
        final saved = await widget.app.addCourseLessonItem(
          courseId: c.id,
          sectionId: widget.sectionId!,
          lessonId: widget.lesson!.id,
          uiType: type,
          title: title,
          meta: metaLabel,
        );
        if (type == MaterialUiType.quiz &&
            _quizMode == QuizSelectionMode.random &&
            saved.quizId != null) {
          await widget.app.updateCourseTestMode(
            courseId: c.id,
            testId: saved.quizId!,
            selectionMode: QuizSelectionMode.random,
            questionCount: bankCount < 10 ? bankCount : 10,
          );
        }
      }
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
    final cs = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(18, 4, 18, 18 + bottomInset),
          child: _selected == null ? _buildGrid(context, cs) : _buildForm(context, cs),
        ),
      ),
    );
  }

  Widget _buildGrid(BuildContext context, ColorScheme cs) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Добавить материал',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          _whereSubtitle,
          style: TextStyle(fontSize: 12.5, color: context.inkSubtle),
        ),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.05,
          children: [
            for (final spec in _kMatTypes)
              Material(
                color: Colors.transparent,
                child: InkWell(
                  key: ValueKey('am-type-${spec.type.name}'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() {
                    _selected = spec.type;
                    _error = null;
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    decoration: EduStyle.cardDecoration(context, radius: 14),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: context.infoBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(spec.icon, size: 19, color: cs.primary),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          spec.label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildForm(BuildContext context, ColorScheme cs) {
    final spec = _kMatTypes.firstWhere((e) => e.type == _selected);
    final t = _selected!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                spec.label,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            TextButton.icon(
              key: const Key('am-back'),
              onPressed: _saving
                  ? null
                  : () => setState(() {
                        _selected = null;
                        _error = null;
                      }),
              icon: const Icon(Icons.chevron_left, size: 18),
              label: const Text('Тип'),
            ),
          ],
        ),
        Text(
          _whereSubtitle,
          style: TextStyle(fontSize: 12.5, color: context.inkSubtle),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const Key('am-title'),
          controller: _title,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Название',
            hintText: spec.placeholder,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 10),
        if (t == MaterialUiType.note)
          TextField(
            key: const Key('am-text'),
            controller: _text,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Текст конспекта',
              hintText: 'Главное по теме на одном экране',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          )
        else if (t == MaterialUiType.video) ...[
          TextField(
            key: const Key('am-url'),
            controller: _url,
            decoration: InputDecoration(
              labelText: 'Ссылка на видео',
              hintText: 'https://…',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('am-dur'),
            controller: _dur,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Длительность, мин',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ] else if (t == MaterialUiType.homework ||
            t == MaterialUiType.practice) ...[
          TextField(
            key: const Key('am-text'),
            controller: _text,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Условие задания',
              hintText: 'Что нужно сделать и как сдать',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          if (t == MaterialUiType.homework) ...[
            const SizedBox(height: 8),
            Text(
              'Срок сдачи задаётся в группе.',
              style: TextStyle(fontSize: 12, color: context.inkSubtle),
            ),
          ],
        ] else if (t == MaterialUiType.quiz) ...[
          TextField(
            key: const Key('am-bank'),
            controller: _bank,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Вопросов в банке',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Набор',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: context.inkSubtle,
            ),
          ),
          const SizedBox(height: 6),
          SegmentedButton<QuizSelectionMode>(
            segments: const [
              ButtonSegment(
                value: QuizSelectionMode.fixed,
                label: Text('Фиксированный'),
              ),
              ButtonSegment(
                value: QuizSelectionMode.random,
                label: Text('Случайные 10'),
              ),
            ],
            selected: {_quizMode},
            onSelectionChanged: (v) => setState(() => _quizMode = v.first),
          ),
        ] else if (t == MaterialUiType.link)
          TextField(
            key: const Key('am-url'),
            controller: _url,
            decoration: InputDecoration(
              labelText: 'Ссылка',
              hintText: 'https://…',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.infoBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Файл прикрепляется после сохранения — в прототипе не выбирается.',
              style: TextStyle(fontSize: 12.5, color: context.infoFg),
            ),
          ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: TextStyle(color: context.dangerFg, fontSize: 13)),
        ],
        const SizedBox(height: 14),
        FilledButton(
          key: const Key('am-save'),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Сохранение…' : 'Добавить'),
        ),
      ],
    );
  }
}
