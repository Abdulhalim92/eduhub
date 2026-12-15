import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'materials_form_screen.dart';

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

/// Экран «Новый материал» (9 типов чипами) по эскизу `MaterialNew`: работает как
/// для урока в группе ([topic]), так и для урока курса ([course], [sectionId],
/// [lesson]). Открывается внутри вкладки (нижнее меню видно). Возвращает `true`,
/// если элемент был успешно добавлен.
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
  return pushInTab<bool>(
    context,
    (_) => _AddMaterialSheet(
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
  MaterialUiType _selected = MaterialUiType.note;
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

  String _typeLabel(AppStrings s, MaterialUiType t) => switch (t) {
        MaterialUiType.note => s.tr3('Конспект', 'Конспект', 'Notes'),
        MaterialUiType.video => s.tr3('Видео', 'Видео', 'Video'),
        MaterialUiType.homework =>
          s.tr3('Домашнее задание', 'Вазифаи хонагӣ', 'Homework'),
        MaterialUiType.quiz => s.tr3('Тест', 'Санҷиш', 'Test'),
        MaterialUiType.practice =>
          s.tr3('Практика на уроке', 'Амалиёт дар дарс', 'In-class practice'),
        MaterialUiType.pdf =>
          s.tr3('PDF-документ', 'Ҳуҷҷати PDF', 'PDF document'),
        MaterialUiType.slides =>
          s.tr3('Презентация', 'Тақдимот', 'Presentation'),
        MaterialUiType.audio => s.tr3('Аудио', 'Аудио', 'Audio'),
        MaterialUiType.link => s.tr3('Ссылка', 'Истинод', 'Link'),
      };

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final spec = _kMatTypes.firstWhere((e) => e.type == _selected);
    final t = _selected;
    return MaterialsFormScreen(
      title: s.matNewMaterial,
      subtitle: _whereSubtitle,
      actions: [
        LiniyaButton(
          key: const Key('am-save'),
          label: _saving ? s.matSaving : s.matPublish,
          icon: Icons.check,
          expanded: true,
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
      ],
      children: [
        MaterialsFieldLabel(s.matMaterialType),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final sp in _kMatTypes)
              LiniyaPillChip(
                key: ValueKey('am-type-${sp.type.name}'),
                label: _typeLabel(s, sp.type),
                icon: sp.icon,
                selected: _selected == sp.type,
                onTap: _saving
                    ? null
                    : () => setState(() {
                          _selected = sp.type;
                          _error = null;
                        }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        MaterialsFieldLabel(s.matFilterName),
        TextField(
          key: const Key('am-title'),
          controller: _title,
          decoration: InputDecoration(
            hintText: spec.placeholder,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 12),
        ..._typeFields(context, t),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: TextStyle(color: context.dangerFg, fontSize: 13)),
        ],
        const SizedBox(height: 14),
        MaterialsNote(text: s.matMaterialOwnership),
      ],
    );
  }

  /// Поля, зависящие от типа материала. Ключи и подписи прежние.
  List<Widget> _typeFields(BuildContext context, MaterialUiType t) {
    InputDecoration deco(String label, {String? hint}) => InputDecoration(
          labelText: label,
          hintText: hint,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        );
    if (t == MaterialUiType.note) {
      return [
        TextField(
          key: const Key('am-text'),
          controller: _text,
          maxLines: 3,
          decoration:
              deco('Текст конспекта', hint: 'Главное по теме на одном экране'),
        ),
      ];
    }
    if (t == MaterialUiType.video) {
      return [
        TextField(
          key: const Key('am-url'),
          controller: _url,
          decoration: deco('Ссылка на видео', hint: 'https://…'),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('am-dur'),
          controller: _dur,
          keyboardType: TextInputType.number,
          decoration: deco('Длительность, мин'),
        ),
      ];
    }
    if (t == MaterialUiType.homework || t == MaterialUiType.practice) {
      return [
        TextField(
          key: const Key('am-text'),
          controller: _text,
          maxLines: 3,
          decoration:
              deco('Условие задания', hint: 'Что нужно сделать и как сдать'),
        ),
        if (t == MaterialUiType.homework) ...[
          const SizedBox(height: 8),
          Text(
            'Срок сдачи задаётся в группе.',
            style: TextStyle(fontSize: 12, color: context.inkSubtle),
          ),
        ],
      ];
    }
    if (t == MaterialUiType.quiz) {
      return [
        TextField(
          key: const Key('am-bank'),
          controller: _bank,
          keyboardType: TextInputType.number,
          decoration: deco('Вопросов в банке'),
        ),
        const SizedBox(height: 10),
        const MaterialsFieldLabel('Набор'),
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
      ];
    }
    if (t == MaterialUiType.link) {
      return [
        TextField(
          key: const Key('am-url'),
          controller: _url,
          decoration: deco('Ссылка', hint: 'https://…'),
        ),
      ];
    }
    return [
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
    ];
  }
}
