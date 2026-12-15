import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/course_models.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/material_content_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'assignment_editor_screen.dart';
import 'assignment_review_section.dart';
import 'material_edit_screen.dart';
import 'material_remind_button.dart';
import 'materials_edu_style.dart';
import 'quiz_settings_sheets.dart';

// ---------------------------------------------------------------------------
// Детерминированные демо-данные и FNV-1a hash как в прототипе materials-flow.html
// ---------------------------------------------------------------------------

int _fnv1aHash(String s) {
  var h = 2166136261;
  for (var i = 0; i < s.length; i++) {
    h ^= s.codeUnitAt(i);
    h = (h * 16777619) & 0xFFFFFFFF;
  }
  return h;
}

const List<List<String>> _kTopicPoints = [
  ['части речи', 'Части речи', 'Признаки частей речи', 'Разбор слова'],
  ['подстанов', 'Метод подстановки', 'Выражение одной переменной', 'Проверка решения'],
  ['калькулятор', 'Аргументы функции', 'Арифметические операции', 'Проверка ввода'],
  ['таблиц', 'Таблица умножения', 'Вывод строк в цикле', 'Форматирование чисел'],
  ['мини-игр', 'Игровой цикл', 'Случайные числа', 'Счёт и условия победы'],
  ['первая программа', 'Первая программа', 'Вывод на экран', 'Запуск кода'],
  ['блок-схем', 'Блок-схема алгоритма', 'Условия и циклы', 'Проверка схемы'],
  ['угадай', 'Случайное число', 'Цикл угадывания', 'Подсказки «больше» и «меньше»'],
  ['двойной удар', 'Двойной удар', 'Поиск вилок', 'Защита от удара'],
  ['связк', 'Связка', 'Вскрытый шах', 'Защита'],
  ['оппозиц', 'Оппозиция', 'Пешечные окончания', 'Правило квадрата'],
  ['позиц', 'Разбор позиций', 'Поиск тактики', 'Запись ходов'],
  ['безударн', 'Безударные гласные', 'Проверочные слова', 'Словарные слова'],
  ['20 слов', 'Правописание слов', 'Проверочные слова', 'Словарный диктант'],
  ['схема платы', 'Схема платы Arduino', 'Пины и питание', 'Подключение к компьютеру'],
  ['прошивк', 'Первая прошивка', 'Среда разработки', 'Загрузка на плату'],
  ['светодиод', 'Светодиод и резистор', 'Схема подключения', 'Скетч мигания'],
  ['алфавит', 'Алфавит и звуки', 'Транскрипция', 'Произношение'],
  ['диалог', 'Диалог', 'Реплики и ответы', 'Понимание на слух'],
  ['пересказ', 'Пересказ текста', 'Ключевые слова', 'Устная речь'],
  ['истори', 'Короткие истории', 'Новые слова', 'Понимание прочитанного'],
  ['дискриминант', 'Формула дискриминанта', 'Корни уравнения', 'Разбор примеров'],
  ['систем', 'Системы уравнений', 'Метод сложения', 'Проверка решения'],
  ['неравенств', 'Неравенства', 'Метод интервалов', 'Графическое решение'],
  ['уравнен', 'Квадратные уравнения', 'Приведённый вид', 'Проверка корней'],
  ['цикл', 'Циклы for и while', 'Условие выхода из цикла', 'Вложенные циклы'],
  ['переменн', 'Переменные и типы данных', 'Присваивание', 'Ввод с клавиатуры'],
  ['функц', 'Определение функции', 'Аргументы и возврат значения', 'Вызов функции'],
  ['словар', 'Словари: ключ и значение', 'Добавление и удаление', 'Перебор словаря'],
  ['списк', 'Списки и индексы', 'Срезы и добавление', 'Перебор списка'],
  ['массив', 'Массивы', 'Индексы', 'Сортировка'],
  ['типы', 'Типы данных', 'Преобразование типов', 'Частые ошибки'],
  ['услови', 'Условия', 'Логические операторы', 'Ветвление'],
  ['алгоритм', 'Алгоритмы и блок-схемы', 'Линейные и ветвящиеся', 'Циклические алгоритмы'],
  ['задач', 'Разбор задач', 'Ввод и вывод', 'Условия и циклы'],
  ['html', 'Семантические теги', 'Структура страницы', 'Доступность'],
  ['визитк', 'Семантическая разметка', 'Стили карточки', 'Проверка вёрстки'],
  ['grid', 'Grid-раскладка', 'Колонки и строки', 'Адаптивность'],
  ['javascript', 'Основы JavaScript', 'Переменные и события', 'Работа с DOM'],
  ['датчик', 'Датчики и моторы', 'Подключение', 'Калибровка'],
  ['программирован', 'Как учить программирование', 'Практика каждый день', 'Разбор ошибок'],
  ['present', 'Present Simple', 'Present Continuous', 'Построение утверждений'],
  ['past', 'Past Simple', 'Past Continuous', 'Неправильные глаголы'],
  ['грамматик', 'Грамматические конструкции', 'Исключения', 'Упражнения'],
];

List<String> _pointsOf(String title, ContentKind kind) {
  final q = title.toLowerCase();
  for (final row in _kTopicPoints) {
    if (q.contains(row[0])) return row.sublist(1);
  }
  return switch (kind) {
    ContentKind.quiz => const [
        'Вопросы на понимание',
        'Задачи по теме',
        'Итоговые задания',
      ],
    ContentKind.assignment => const [
        'Задание по теме',
        'Оформление ответа',
        'Самопроверка',
      ],
    ContentKind.material => const [
        'Главные понятия темы',
        'Разбор примеров',
        'Вопросы для закрепления',
      ],
  };
}

const Map<MaterialUiType, String> _kMockDesc = {
  MaterialUiType.pdf:
      'Текстовый документ для самостоятельного чтения: теория, разобранные примеры и вопросы для самопроверки.',
  MaterialUiType.video:
      'Видеоразбор с примерами на экране. Можно смотреть в своём темпе и возвращаться к сложным моментам.',
  MaterialUiType.slides:
      'Презентация к занятию: определения, схемы и выводы — по одному тезису на слайд.',
  MaterialUiType.audio:
      'Аудиозапись к занятию: диалог и пояснения преподавателя. Удобно слушать по дороге.',
  MaterialUiType.note:
      'Краткий конспект: главное по теме на одном экране, без лишних подробностей.',
  MaterialUiType.link:
      'Внешний ресурс: справочник с примерами. Откроется в браузере — интернет нужен только для этого материала.',
};

class _SampleQ {
  const _SampleQ(this.question, this.options, this.correctIndex);
  final String question;
  final List<String> options;
  final int correctIndex;
}

const Map<String, List<_SampleQ>> _kQBank = {
  'Информатика': [
    _SampleQ('Что выведет код  for i in range(3): print(i) ?',
        ['0 1 2', '1 2 3', '0 1 2 3', '3'], 0),
    _SampleQ(
        'Какой тип у значения 3 / 2 в Python 3?', ['int', 'float', 'str', 'bool'], 1),
    _SampleQ(
        'Что делает оператор return в функции?',
        [
          'Завершает функцию и возвращает значение',
          'Печатает значение',
          'Создаёт переменную',
          'Повторяет цикл',
        ],
        0),
    _SampleQ('Как получить длину списка a?',
        ['len(a)', 'a.size()', 'count(a)', 'a.length'], 0),
    _SampleQ('Какое ключевое слово создаёт функцию?',
        ['def', 'fun', 'function', 'lambda'], 0),
    _SampleQ(
        'Что хранит словарь?',
        ['Пары «ключ — значение»', 'Только числа', 'Строки по порядку', 'Модули'],
        0),
    _SampleQ('Какой цикл выполняется, пока условие истинно?',
        ['while', 'for', 'if', 'def'], 0),
    _SampleQ('Как записать комментарий в Python?',
        ['# текст', '// текст', '<!-- текст -->', '/* текст */'], 0),
  ],
  'Математика': [
    _SampleQ('Чему равен дискриминант уравнения x² − 5x + 6 = 0?',
        ['1', '25', '49', '−1'], 0),
    _SampleQ('Сколько корней у уравнения, если D = 0?',
        ['Один', 'Два', 'Ни одного', 'Бесконечно много'], 0),
    _SampleQ('Чему равна сумма корней уравнения x² − 5x + 6 = 0?',
        ['5', '6', '−5', '1'], 0),
    _SampleQ(
        'Какой метод удобнее для системы  { x + y = 5, x − y = 1 }?',
        ['Метод сложения', 'Метод интервалов', 'Графический', 'Подбор'],
        0),
    _SampleQ('Решением неравенства 2x > 6 является…',
        ['x > 3', 'x < 3', 'x ≥ 3', 'x ≤ 3'], 0),
    _SampleQ('Чему равна производная функции y = x²?',
        ['2x', 'x', '2', 'x³ / 3'], 0),
    _SampleQ('Как называется график функции y = kx + b?',
        ['Прямая', 'Парабола', 'Гипербола', 'Окружность'], 0),
    _SampleQ('Чему равен корень уравнения 3x − 9 = 0?',
        ['3', '−3', '9', '1 / 3'], 0),
  ],
  'Английский язык': [
    _SampleQ('She ___ to school every day.',
        ['goes', 'go', 'going', 'gone'], 0),
    _SampleQ(
        'Which sentence is in Past Simple?',
        [
          'I visited my friend yesterday.',
          'I visit my friend every day.',
          'I am visiting my friend now.',
          'I will visit my friend.',
        ],
        0),
    _SampleQ('Choose the correct form: They ___ football now.',
        ['are playing', 'play', 'plays', 'played'], 0),
    _SampleQ('What is the plural of "child"?',
        ['children', 'childs', 'childes', 'childrens'], 0),
    _SampleQ('Which word is an adjective?',
        ['happy', 'quickly', 'run', 'table'], 0),
    _SampleQ('Choose the correct article: ___ apple',
        ['an', 'a', 'the', '—'], 0),
    _SampleQ('He ___ in London since 2019.',
        ['has lived', 'live', 'lives', 'lived'], 0),
    _SampleQ('What does "to read" mean in Russian?',
        ['читать', 'писать', 'говорить', 'слушать'], 0),
  ],
};

class _MockMeta {
  const _MockMeta({
    required this.points,
    required this.pages,
    required this.slides,
    required this.dur,
    required this.size,
    required this.url,
  });

  final List<String> points;
  final int pages;
  final int slides;
  final String dur;
  final String size;
  final String url;
}

class _AttFile {
  const _AttFile(this.name, this.size, this.uiType);
  final String name;
  final String size;
  final MaterialUiType? uiType; // null == csv
}

MaterialUiType _resolveUiType({
  MaterialUiType? explicit,
  required ContentKind kind,
  MaterialFormat? format,
  AssignmentKind? assignmentKind,
}) {
  if (explicit != null) return explicit;
  if (kind == ContentKind.quiz) return MaterialUiType.quiz;
  if (kind == ContentKind.assignment) {
    return assignmentKind == AssignmentKind.practice
        ? MaterialUiType.practice
        : MaterialUiType.homework;
  }
  return switch (format) {
    MaterialFormat.pdf => MaterialUiType.pdf,
    MaterialFormat.video => MaterialUiType.video,
    MaterialFormat.slides => MaterialUiType.slides,
    MaterialFormat.audio => MaterialUiType.audio,
    MaterialFormat.note => MaterialUiType.note,
    MaterialFormat.link || null => MaterialUiType.link,
  };
}

String _fmtMb(int tenths) {
  final whole = tenths ~/ 10;
  final dec = tenths % 10;
  return '$whole,$dec МБ';
}

_MockMeta _computeMockMeta(
  String title,
  ContentKind kind,
  MaterialUiType uiType,
  String durOrSize,
) {
  final h = _fnv1aHash(title);
  final minM = RegExp(r'(\d+)\s*мин').firstMatch(durOrSize);
  final slidesM = RegExp(r'(\d+)\s*слайд').firstMatch(durOrSize);
  final szM = RegExp(r'([\d,]+)\s*МБ').firstMatch(durOrSize);
  final parsedMin = minM != null ? int.tryParse(minM.group(1)!) : null;
  final parsedSlides =
      slidesM != null ? int.tryParse(slidesM.group(1)!) : null;
  final secStr = (h % 60).toString().padLeft(2, '0');

  return _MockMeta(
    points: _pointsOf(title, kind),
    pages: uiType == MaterialUiType.note ? 1 + (h % 3) : 6 + (h % 17),
    slides: parsedSlides ?? (9 + (h % 14)),
    dur: uiType == MaterialUiType.video
        ? '${parsedMin ?? (7 + h % 13)}:$secStr'
        : '${parsedMin ?? (3 + h % 7)}:$secStr',
    size: szM != null
        ? '${szM.group(1)} МБ'
        : switch (uiType) {
            MaterialUiType.pdf => _fmtMb(5 + (h % 19)),
            MaterialUiType.video => '${24 + (h % 70)} МБ',
            MaterialUiType.slides => _fmtMb(8 + (h % 22)),
            MaterialUiType.audio => _fmtMb(3 + (h % 6)),
            _ => '0,2 МБ',
          },
    url:
        'example.org/${kind == ContentKind.material ? 'page' : 'file'}/${1000 + (h % 9000)}',
  );
}

List<_AttFile> _computeAttachments(
  String title,
  ContentKind kind,
  MaterialUiType uiType,
  _MockMeta m,
  List<String> explicitAttachments,
) {
  final h = _fnv1aHash('${title}f');
  final base = title
      .replaceFirst(RegExp(r'^[^:]+:\s*'), '')
      .replaceFirst(RegExp(r'\s*\(.*\)$'), '');
  final out = <_AttFile>[];
  if (kind == ContentKind.material) {
    final ext = switch (uiType) {
      MaterialUiType.pdf => 'pdf',
      MaterialUiType.video => 'mp4',
      MaterialUiType.slides => 'pptx',
      MaterialUiType.audio => 'mp3',
      MaterialUiType.note => 'pdf',
      _ => null,
    };
    if (ext != null) {
      out.add(_AttFile('$base.$ext', m.size, uiType));
    }
    if (uiType == MaterialUiType.note && h % 2 == 1) {
      out.add(_AttFile('Иллюстрации.pdf', _fmtMb(6 + (h % 9)), MaterialUiType.pdf));
    }
  } else if (kind == ContentKind.assignment) {
    out.add(_AttFile('Условие: $base.pdf', _fmtMb(2 + (h % 9)), MaterialUiType.pdf));
    if (h % 2 == 1) {
      out.add(const _AttFile('Данные для задания.csv', '18 КБ', null));
    }
  }
  for (final a in explicitAttachments) {
    if (!out.any((e) => e.name == a)) {
      out.add(_AttFile(a, '0,4 МБ', MaterialUiType.pdf));
    }
  }
  return out;
}

/// Экран просмотра элемента: объединяет материал, задание, тест группы,
/// элемент урока курса и тест курса (1-в-1 по прототипу `elPageHtml`).
class ItemDetailScreen extends StatefulWidget {
  const ItemDetailScreen._({
    required this.appState,
    this.topic,
    this.item,
    this.progress,
    this.courses = const [],
    this.course,
    this.sectionIndex,
    this.lessonIndex,
    this.lesson,
    this.lessonItem,
    this.courseTest,
    this.centerTopics = const [],
    this.onGotoTopic,
  });

  factory ItemDetailScreen.groupItem({
    Key? key,
    required AppState appState,
    required Topic topic,
    required ContentItem item,
    ItemProgress? progress,
    List<Course> courses = const [],
  }) =>
      ItemDetailScreen._(
        appState: appState,
        topic: topic,
        item: item,
        progress: progress,
        courses: courses,
      );

  factory ItemDetailScreen.courseItem({
    Key? key,
    required AppState appState,
    required Course course,
    required int sectionIndex,
    required int lessonIndex,
    required CourseLesson lesson,
    required CourseLessonItem lessonItem,
    List<Topic> centerTopics = const [],
    void Function(int topicId)? onGotoTopic,
  }) =>
      ItemDetailScreen._(
        appState: appState,
        course: course,
        sectionIndex: sectionIndex,
        lessonIndex: lessonIndex,
        lesson: lesson,
        lessonItem: lessonItem,
        centerTopics: centerTopics,
        onGotoTopic: onGotoTopic,
      );

  factory ItemDetailScreen.courseTest({
    Key? key,
    required AppState appState,
    required Course course,
    required CourseTest test,
    List<Topic> centerTopics = const [],
  }) =>
      ItemDetailScreen._(
        appState: appState,
        course: course,
        courseTest: test,
        centerTopics: centerTopics,
      );

  final AppState appState;
  final Topic? topic;
  final ContentItem? item;
  final ItemProgress? progress;
  final List<Course> courses;
  final Course? course;
  final int? sectionIndex;
  final int? lessonIndex;
  final CourseLesson? lesson;
  final CourseLessonItem? lessonItem;
  final CourseTest? courseTest;
  final List<Topic> centerTopics;
  final void Function(int topicId)? onGotoTopic;

  @override
  State<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends State<ItemDetailScreen> {
  late Topic? _topic = widget.topic;
  late ContentItem? _item = widget.item;
  late ItemProgress _progress = widget.progress ?? ItemProgress.zero;
  late Course? _course = widget.course;
  late CourseTest? _courseTest = widget.courseTest;
  late List<Course> _courses = widget.courses;
  late List<Topic> _centerTopics = widget.centerTopics;

  List<AssignmentSubmission> _submissions = const [];
  bool _loadingSubs = false;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    final it = _item;
    if (it != null && it.kind == ContentKind.assignment) {
      await _loadSubmissions();
    }
    if (_courses.isEmpty && _course == null) {
      await _loadCoursesCatalog();
    }
    if ((_courseTest != null || widget.lessonItem != null) &&
        _centerTopics.isEmpty) {
      await _loadCenterTopics();
    }
  }

  Future<void> _loadCoursesCatalog() async {
    try {
      final cid = widget.appState.session?.tenantId;
      final res = await Future.wait<List<Course>>([
        widget.appState.listMyCourses(),
        if (cid != null) widget.appState.listCenterCourses(cid),
      ]);
      if (!mounted) return;
      setState(() {
        _courses = [
          ...res[0],
          if (res.length > 1) ...res[1],
        ];
      });
    } catch (_) {}
  }

  Future<void> _loadCenterTopics() async {
    try {
      final t = await widget.appState.materials.topics();
      if (!mounted) return;
      setState(() => _centerTopics = t);
    } catch (_) {}
  }

  Future<void> _loadSubmissions() async {
    final it = _item;
    if (it == null) return;
    setState(() => _loadingSubs = true);
    try {
      final subs = await widget.appState.materials.submissions(it.id);
      if (!mounted) return;
      setState(() {
        _submissions = subs;
        _progress = ItemProgress(
          total: _progress.total,
          opened: _progress.opened < subs.length ? subs.length : _progress.opened,
          submitted: subs.length,
          graded: subs.where((s) => s.isGraded).length,
        );
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingSubs = false);
    }
  }

  Future<void> _reloadGroupItem() async {
    final t = _topic;
    final it = _item;
    if (t == null || it == null) return;
    try {
      final topics = await widget.appState.materials.topics(groupId: t.groupId);
      final matchTopic = topics.where((x) => x.id == t.id).firstOrNull;
      final matchItem =
          matchTopic?.items.where((x) => x.id == it.id).firstOrNull;
      if (mounted && matchTopic != null && matchItem != null) {
        setState(() {
          _topic = matchTopic;
          _item = matchItem;
        });
      }
      if (matchItem?.kind == ContentKind.assignment) {
        await _loadSubmissions();
      }
    } catch (_) {}
  }

  Future<void> _reloadCourse() async {
    final c = _course;
    if (c == null) return;
    try {
      final list = c.isPersonal
          ? await widget.appState.listMyCourses()
          : await widget.appState.listCenterCourses(c.centerId!);
      final updated = list.where((x) => x.id == c.id).firstOrNull;
      if (updated != null && mounted) {
        setState(() {
          _course = updated;
          if (_courseTest != null) {
            _courseTest = updated.tests
                .where((x) => x.id == _courseTest!.id)
                .firstOrNull ??
                _courseTest;
          }
        });
      }
      await _loadCenterTopics();
    } catch (_) {}
  }

  (Course?, CourseTest?) _findQuizSource(int? quizId) {
    if (quizId == null) return (null, null);
    for (final c in _courses) {
      for (final qt in c.tests) {
        if (qt.id == quizId) return (c, qt);
      }
    }
    return (null, null);
  }

  String _subjectOfGroup(int groupId) {
    final g = widget.appState.groups.where((x) => x.id == groupId).firstOrNull;
    if (g?.courseId != null) {
      final c = _courses.where((x) => x.id == g!.courseId).firstOrNull;
      if (c != null) return c.subject;
    }
    return 'Информатика';
  }

  List<CourseTestUse> _usesForTest(int testId) {
    final out = <CourseTestUse>[];
    for (final t in _centerTopics) {
      final g = widget.appState.groups
          .where((x) => x.id == t.groupId)
          .firstOrNull;
      if (g == null) continue;
      for (final it in t.items) {
        if (it.quizId == testId && !it.isQuizCopy) {
          out.add(CourseTestUse(group: g, topic: t, item: it));
        }
      }
    }
    return out;
  }

  List<Topic> _usesForLesson(int courseId, String lessonId, String itemTitle) {
    return [
      for (final t in _centerTopics)
        if (t.sourceCourseId == courseId &&
            t.sourceLessonId == lessonId &&
            t.items.any((x) => x.title == itemTitle))
          t,
    ];
  }

  Future<void> _openEdit() async {
    final it = _item;
    final t = _topic;
    if (it == null || t == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Редактирование шаблона — в разделе «Структура курса»'),
        ),
      );
      return;
    }
    final s = L10n.of(context);
    if (it.kind == ContentKind.assignment) {
      final saved = await pushInTab<ContentItem>(
        context,
        (_) => AssignmentEditorScreen(
          appState: widget.appState,
          topic: t,
          existing: it,
        ),
      );
      if (saved != null && mounted) {
        setState(() => _item = saved);
        await _loadSubmissions();
      }
    } else if (it.kind == ContentKind.material) {
      try {
        final d = await widget.appState.materials.detail(it.id);
        if (!mounted) return;
        final v = await pushInTab<MaterialVersion>(
          context,
          (_) => MaterialEditScreen(appState: widget.appState, detail: d),
        );
        if (v != null && mounted) await _reloadGroupItem();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
        }
      }
    }
  }

  Future<void> _gradeSubmission(AssignmentSubmission sub, int maxPoints) async {
    final graded = await showAssignmentGradeDialog(
      context,
      widget.appState,
      submission: sub,
      maxPoints: maxPoints,
    );
    if (graded != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(L10n.of(context).gradeSaved)));
      await _loadSubmissions();
    }
  }

  void _openFilePreview(_AttFile file, String itemTitle) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FilePreviewScreen(
          fileName: file.name,
          fileSize: file.size,
          parentTitle: itemTitle,
          uiType: file.uiType,
        ),
      ),
    );
  }

  String _screenTitle() {
    if (_courseTest != null) return _courseTest!.title;
    if (widget.lessonItem != null) {
      if (widget.lessonItem!.uiType == MaterialUiType.quiz &&
          widget.lessonItem!.quizId != null &&
          _course != null) {
        final ct = _course!.tests
            .where((t) => t.id == widget.lessonItem!.quizId)
            .firstOrNull;
        if (ct != null) return ct.title;
      }
      return widget.lessonItem!.title;
    }
    return _item?.title ?? '';
  }

  bool get _canShowEdit {
    if (_item == null) return false;
    return _item!.kind != ContentKind.quiz;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: _screenTitle(),
            subtitle: _topic?.groupName,
            onBack: () => Navigator.of(context).maybePop(),
            actions: [
              if (_canShowEdit)
                LiniyaHeaderButton(
                  key: const Key('item-detail-edit'),
                  icon: Icons.edit_outlined,
                  semanticLabel: 'Редактировать',
                  onPressed: _openEdit,
                ),
            ],
          ),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_courseTest != null && _course != null) {
      return _buildCourseTestBody(context, _course!, _courseTest!);
    }
    if (widget.lessonItem != null && _course != null) {
      final li = widget.lessonItem!;
      if (li.uiType == MaterialUiType.quiz && li.quizId != null) {
        final ct = _course!.tests.where((t) => t.id == li.quizId).firstOrNull;
        if (ct != null) {
          return _buildCourseTestBody(context, _course!, ct);
        }
      }
      return _buildLessonItemBody(context, _course!, li);
    }
    final it = _item!;
    final t = _topic!;
    if (it.kind == ContentKind.quiz) {
      return _buildGroupQuizBody(context, t, it);
    }
    return _buildGroupStandardBody(context, t, it);
  }

  // ---------------------------------------------------------------------------
  // 1. Тест курса
  // ---------------------------------------------------------------------------

  Widget _buildCourseTestBody(
      BuildContext context, Course c, CourseTest test) {
    final cs = Theme.of(context).colorScheme;
    final uses = _usesForTest(test.id);
    final bank = test.effectiveBankCount;
    final n = test.effectiveQuestionCount;
    final modeText = test.selectionMode == QuizSelectionMode.random
        ? 'случайные $n'
        : 'фиксированный набор';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        DecoratedBox(
          decoration: EduStyle.cardDecoration(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    EduBadge(
                      icon: Icons.quiz_outlined,
                      text: 'Тест курса',
                      backgroundColor: context.infoBg,
                      foregroundColor: context.infoFg,
                    ),
                    EduBadge(text: c.subject),
                  ],
                ),
                const SizedBox(height: 6),
                EduInfoRow(label: 'Курс', value: c.title),
                EduInfoRow(
                  label: 'Набор',
                  value:
                      'Банк: $bank ${EduStyle.plural(bank, 'вопрос', 'вопроса', 'вопросов')} · $modeText',
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('test-detail-settings'),
                  onPressed: () async {
                    final changed = await showQuizCourseSettingsSheet(
                      context,
                      widget.appState,
                      course: c,
                      test: test,
                      uses: uses,
                      onOpenGroupUse: (u) async {
                        final (srcCourse, _) = _findQuizSource(u.item.quizId);
                        final ch = await showQuizGroupSettingsSheet(
                          context,
                          widget.appState,
                          topic: u.topic,
                          item: u.item,
                          sourceCourse: srcCourse ?? c,
                          fromCourse: true,
                        );
                        if (ch == true) await _reloadCourse();
                      },
                    );
                    if (changed == true) await _reloadCourse();
                  },
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Настройки теста'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _SectionHeaderRow(
          title: 'Примеры вопросов',
          trailing: '3 из $bank',
        ),
        const SizedBox(height: 8),
        ..._buildQuestions(context, '${test.id}', c.subject),
        const SizedBox(height: 16),
        _SectionHeaderRow(
          title: 'Группы, где используется',
          trailing: '${uses.length}',
        ),
        const SizedBox(height: 8),
        if (uses.isEmpty)
          Text(
            'Тест пока не добавлен ни в одну тему.',
            style: TextStyle(fontSize: 13, color: context.inkSubtle),
          )
        else
          DecoratedBox(
            decoration: EduStyle.cardDecoration(context),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(LiniyaRadii.card),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < uses.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: context.hairline),
                    ListTile(
                      dense: true,
                      title: Text(
                        '${uses[i].group.name} · ${uses[i].topic.title}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        EduStyle.quizCfgText(uses[i].item.quizConfig),
                        style: TextStyle(fontSize: 12, color: context.inkSubtle),
                      ),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () async {
                        final ch = await showQuizGroupSettingsSheet(
                          context,
                          widget.appState,
                          topic: uses[i].topic,
                          item: uses[i].item,
                          sourceCourse: c,
                          fromCourse: true,
                        );
                        if (ch == true) await _reloadCourse();
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Тест в группе
  // ---------------------------------------------------------------------------

  Widget _buildGroupQuizBody(
      BuildContext context, Topic t, ContentItem it) {
    final (srcCourse, srcTest) = _findQuizSource(it.quizId);
    final cfg = it.quizConfig ??
        const QuizGroupConfig(
          openDate: '',
          closeDate: '',
          attempts: 2,
          passPct: 60,
        );
    final scheduled = it.status == PublishStatus.published &&
        it.openAt != null &&
        it.openAt!.isAfter(DateTime.now());
    final cfgParts = EduStyle.quizCfgText(cfg)
        .split(' · ')
        .where((e) => e.isNotEmpty)
        .toList();
    final subject = srcCourse?.subject ?? _subjectOfGroup(t.groupId);
    final group =
        widget.appState.groups.where((g) => g.id == t.groupId).firstOrNull;
    final rows = _buildQuizStudentRows(group, t, it, cfg);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        DecoratedBox(
          decoration: EduStyle.cardDecoration(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    EduBadge(
                      icon: Icons.quiz_outlined,
                      text: 'Тест',
                      backgroundColor: context.infoBg,
                      foregroundColor: context.infoFg,
                    ),
                    _statusBadge(context, it.status),
                    EduBadge(
                      icon: it.isQuizCopy
                          ? Icons.content_copy
                          : srcCourse != null
                              ? Icons.link
                              : Icons.person_outline,
                      text: it.isQuizCopy
                          ? 'копия для группы'
                          : srcCourse != null
                              ? 'из курса «${srcCourse.title}»'
                              : 'собственный тест',
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                EduInfoRow(
                    label: 'Группа и урок', value: '${t.groupName} · ${t.title}'),
                EduInfoRow(label: 'Видимость', value: _visText(it, scheduled)),
                if (cfgParts.isEmpty)
                  const EduInfoRow(
                    label: 'Настройки',
                    value: 'Даты, попытки и проходной балл не заданы',
                  )
                else
                  for (final part in cfgParts)
                    EduInfoRow(
                      label: part.startsWith('проходной')
                          ? 'Проходной балл'
                          : (part.contains('попыт') || part.contains('лимит'))
                              ? 'Попытки'
                              : 'Даты',
                      value: RegExp(r'^\d+\s+попыт').hasMatch(part)
                          ? part.replaceFirst(RegExp(r'\s+попыт.*$'), '')
                          : part,
                    ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('group-quiz-settings-btn'),
                  onPressed: () async {
                    final ch = await showQuizGroupSettingsSheet(
                      context,
                      widget.appState,
                      topic: t,
                      item: it,
                      sourceCourse: srcCourse,
                    );
                    if (ch == true) await _reloadGroupItem();
                  },
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Настройки теста'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _SectionHeaderRow(
          title: 'Результаты',
          trailing: _progress.total > 0 && it.status == PublishStatus.published
              ? '${_progress.submitted} из ${_progress.total} сдали'
              : null,
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty ||
            it.status != PublishStatus.published ||
            scheduled)
          Text(_noStatsText(it, scheduled),
              style: TextStyle(fontSize: 13, color: context.inkSubtle))
        else
          for (final r in rows) _StudentStatusTile(row: r),
        if (srcTest != null) ...[
          const SizedBox(height: 16),
          _SectionHeaderRow(
            title: 'Примеры вопросов',
            trailing: '3 из ${srcTest.effectiveBankCount}',
          ),
          const SizedBox(height: 8),
          ..._buildQuestions(context, '${srcTest.id}', subject),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3. Обычный элемент темы группы (материал или задание)
  // ---------------------------------------------------------------------------

  Widget _buildGroupStandardBody(
      BuildContext context, Topic t, ContentItem it) {
    final s = L10n.of(context);
    final uiType = _resolveUiType(
      explicit: it.uiType,
      kind: it.kind,
      format: it.format,
      assignmentKind: it.assignmentKind,
    );
    final meta =
        _computeMockMeta(it.title, it.kind, uiType, it.durOrSize);
    final files = _computeAttachments(
        it.title, it.kind, uiType, meta, it.attachments);
    final scheduled = it.status == PublishStatus.published &&
        it.openAt != null &&
        it.openAt!.isAfter(DateTime.now());
    final isMat = it.kind == ContentKind.material;
    final kindLine = isMat
        ? '${s.kindMaterial} · ${s.formatLabel(it.format?.name ?? 'link')}'
        : '${s.kindAssignment} · ${uiType == MaterialUiType.practice ? 'Практика (на уроке)' : 'Домашнее'}';
    final desc = isMat
        ? 'Материал к уроку «${t.title}». ${_kMockDesc[uiType] ?? _kMockDesc[MaterialUiType.note]!}'
        : it.text.trim().isNotEmpty
            ? it.text
            : 'Выполните задание по уроку «${t.title}»: ${meta.points.join('; ')}. ${uiType == MaterialUiType.practice ? 'Работа рассчитана на 20 минут урока.' : 'Ответ прикрепите файлом или текстом до указанного срока.'}';

    final group =
        widget.appState.groups.where((g) => g.id == t.groupId).firstOrNull;
    final rows = isMat
        ? _buildMaterialStudentRows(group, t, it)
        : _buildAssignmentStudentRows(group, t, it);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        DecoratedBox(
          decoration: EduStyle.cardDecoration(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    EduBadge(
                      icon: _iconForUiType(uiType),
                      text: kindLine,
                      backgroundColor: context.infoBg,
                      foregroundColor: context.infoFg,
                    ),
                    _statusBadge(context, it.status),
                    if (it.isOwn)
                      EduBadge(
                        icon: Icons.person_outline,
                        text: 'мой материал',
                        backgroundColor: context.infoBg,
                        foregroundColor: context.infoFg,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                EduInfoRow(
                    label: 'Группа и урок', value: '${t.groupName} · ${t.title}'),
                EduInfoRow(label: 'Видимость', value: _visText(it, scheduled)),
                if (isMat) ...[
                  const SizedBox(height: 12),
                  _ProtoViewer(
                    uiType: uiType,
                    title: it.title,
                    meta: meta,
                    noteBody: it.text.isNotEmpty ? it.text : null,
                  ),
                ],
                const SizedBox(height: 10),
                Text(desc, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                if (!isMat) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _statPill(
                        context,
                        '${it.maxPoints}',
                        EduStyle.plural(it.maxPoints, 'балл', 'балла', 'баллов'),
                      ),
                      if (uiType == MaterialUiType.practice)
                        _statPill(context, '20', 'минут'),
                      if (it.dueAt != null)
                        _statPill(context, s.formatDate(it.dueAt!), 'срок'),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                ..._pointsBullets(context, meta.points),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const _SectionHeaderRow(title: 'Вложения'),
        const SizedBox(height: 8),
        if (files.isEmpty)
          Text('Файлов нет.',
              style: TextStyle(fontSize: 13, color: context.inkSubtle))
        else
          DecoratedBox(
            decoration: EduStyle.cardDecoration(context),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(LiniyaRadii.card),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < files.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: context.hairline),
                    ListTile(
                      key: ValueKey('att-$i'),
                      dense: true,
                      leading: Icon(Icons.attach_file,
                          size: 20, color: context.infoFg),
                      title: Text(files[i].name,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text(files[i].size,
                          style: TextStyle(
                              fontSize: 11.5, color: context.inkSubtle)),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () => _openFilePreview(files[i], it.title),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
        _SectionHeaderRow(
          title: isMat ? s.matWhoOpened : 'Сданные работы',
          trailing: _progress.total > 0 &&
                  it.status == PublishStatus.published &&
                  !scheduled
              ? '${isMat ? _progress.opened : _progress.submitted} из ${_progress.total}${!isMat && _progress.toReview > 0 ? ' · ${_progress.toReview} на проверке' : ''}'
              : null,
        ),
        const SizedBox(height: 8),
        if (_loadingSubs && _submissions.isEmpty)
          const Center(
              child: Padding(
            padding: EdgeInsets.all(16),
            child: CircularProgressIndicator(),
          ))
        else if (rows.isEmpty ||
            it.status != PublishStatus.published ||
            scheduled)
          Text(_noStatsText(it, scheduled),
              style: TextStyle(fontSize: 13, color: context.inkSubtle))
        else
          for (final r in rows)
            _StudentStatusTile(
              row: r,
              onReview: r.submission != null
                  ? () => _gradeSubmission(r.submission!, it.maxPoints)
                  : null,
            ),
        if (isMat &&
            it.status == PublishStatus.published &&
            !scheduled &&
            rows.any((r) => r.tone == _PillTone.off))
          RemindUnopenedButton(
            count: rows.where((r) => r.tone == _PillTone.off).length,
            // Напоминаний нет на сервере: в режиме API кнопка отключена.
            available: widget.appState.mode == DataMode.mock,
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 4. Элемент урока курса
  // ---------------------------------------------------------------------------

  Widget _buildLessonItemBody(
      BuildContext context, Course c, CourseLessonItem li) {
    final s = L10n.of(context);
    final sec = widget.sectionIndex != null &&
            widget.sectionIndex! >= 0 &&
            widget.sectionIndex! < c.sections.length
        ? c.sections[widget.sectionIndex!]
        : null;
    final l = widget.lesson!;
    final isMat = !li.isAssignment && !li.isQuiz;
    final kind = li.isQuiz
        ? ContentKind.quiz
        : li.isAssignment
            ? ContentKind.assignment
            : ContentKind.material;
    final meta = _computeMockMeta(li.title, kind, li.uiType, li.meta);
    final files = _computeAttachments(li.title, kind, li.uiType, meta, const []);
    final kindLabel = switch (li.uiType) {
      MaterialUiType.quiz => 'Тест',
      MaterialUiType.practice => 'Задание · практика',
      MaterialUiType.homework => 'Задание · домашнее',
      _ => 'Материал · ${s.formatLabel(li.uiType.name)}',
    };
    final desc = isMat
        ? 'Материал к уроку «${l.title}». ${_kMockDesc[li.uiType] ?? _kMockDesc[MaterialUiType.note]!}'
        : li.text.isNotEmpty
            ? li.text
            : 'Выполните задание по уроку «${l.title}»: ${meta.points.join('; ')}. ${li.uiType == MaterialUiType.practice ? 'Работа рассчитана на 20 минут урока.' : 'Ответ прикрепите файлом или текстом до указанного срока.'}';
    final uses = _usesForLesson(c.id, l.id, li.title);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        DecoratedBox(
          decoration: EduStyle.cardDecoration(context),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    EduBadge(
                      icon: _iconForUiType(li.uiType),
                      text: kindLabel,
                      backgroundColor: context.infoBg,
                      foregroundColor: context.infoFg,
                    ),
                    if (li.meta.isNotEmpty) EduBadge(text: li.meta),
                  ],
                ),
                const SizedBox(height: 6),
                EduInfoRow(label: 'Курс', value: c.title),
                EduInfoRow(
                  label: 'Урок',
                  value:
                      '${sec != null ? 'Раздел ${(widget.sectionIndex ?? 0) + 1}. ${sec.title} · ' : ''}Урок ${(widget.lessonIndex ?? 0) + 1}. ${l.title}',
                ),
                if (isMat) ...[
                  const SizedBox(height: 12),
                  _ProtoViewer(
                    uiType: li.uiType,
                    title: li.title,
                    meta: meta,
                    noteBody: li.text.isNotEmpty ? li.text : null,
                  ),
                ],
                const SizedBox(height: 10),
                Text(desc, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                if (!isMat) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _statPill(
                        context,
                        '${li.maxPoints}',
                        EduStyle.plural(li.maxPoints, 'балл', 'балла', 'баллов'),
                      ),
                      if (li.uiType == MaterialUiType.practice)
                        _statPill(context, '20', 'минут'),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const EduInfoRow(
                      label: 'Срок', value: 'Задаётся при добавлении в группу'),
                ],
                const SizedBox(height: 10),
                ..._pointsBullets(context, meta.points),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const _SectionHeaderRow(title: 'Вложения'),
        const SizedBox(height: 8),
        if (files.isEmpty)
          Text('Файлов нет.',
              style: TextStyle(fontSize: 13, color: context.inkSubtle))
        else
          DecoratedBox(
            decoration: EduStyle.cardDecoration(context),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(LiniyaRadii.card),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < files.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: context.hairline),
                    ListTile(
                      key: ValueKey('att-$i'),
                      dense: true,
                      leading: Icon(Icons.attach_file,
                          size: 20, color: context.infoFg),
                      title: Text(files[i].name,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text(files[i].size,
                          style: TextStyle(
                              fontSize: 11.5, color: context.inkSubtle)),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () => _openFilePreview(files[i], li.title),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
        _SectionHeaderRow(
          title: 'Где используется',
          trailing: '${uses.length}',
        ),
        const SizedBox(height: 8),
        if (uses.isEmpty)
          Text(
            'Урок пока не используется ни в одной группе.',
            style: TextStyle(fontSize: 13, color: context.inkSubtle),
          )
        else
          DecoratedBox(
            decoration: EduStyle.cardDecoration(context),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(LiniyaRadii.card),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < uses.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: context.hairline),
                    ListTile(
                      dense: true,
                      title: Text(
                        '${uses[i].groupName} · ${uses[i].title}',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Урок курса в группе',
                        style: TextStyle(fontSize: 12, color: context.inkSubtle),
                      ),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: widget.onGotoTopic == null
                          ? null
                          : () {
                              Navigator.pop(context);
                              widget.onGotoTopic!(uses[i].id);
                            },
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Вспомогательные блоки и генерация строк учеников
  // ---------------------------------------------------------------------------

  List<Widget> _buildQuestions(
      BuildContext context, String testId, String subject) {
    final bank = _kQBank[subject] ?? _kQBank['Информатика']!;
    final h = _fnv1aHash(testId);
    final out = <Widget>[];
    for (var i = 0; i < 3; i++) {
      final q = bank[(h + i * 3) % bank.length];
      out.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DecoratedBox(
            decoration: EduStyle.cardDecoration(context, radius: 14),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}. ${q.question}',
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (var j = 0; j < q.options.length; j++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Icon(
                            j == q.correctIndex
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            size: 16,
                            color: j == q.correctIndex
                                ? context.successFg
                                : context.inkSubtle,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              q.options[j],
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: j == q.correctIndex
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: j == q.correctIndex
                                    ? context.successFg
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return out;
  }

  List<_StudentRow> _buildMaterialStudentRows(
    TeacherGroup? group,
    Topic t,
    ContentItem it,
  ) {
    final students = group?.students ?? const <GroupStudent>[];
    if (students.isEmpty) return const [];
    final opened = _progress.opened;
    final dateShort = _shortTopicDate(t.lessonDate);
    return [
      for (var i = 0; i < students.length; i++)
        (() {
          final st = students[i];
          final h = _fnv1aHash('${t.id}:${it.id}:${st.name}');
          if (i < opened) {
            final hh = (16 + h % 5).toString().padLeft(2, '0');
            final mm = ((h >> 3) % 60).toString().padLeft(2, '0');
            return _StudentRow(
              name: st.name,
              sub: '$dateShort, $hh:$mm',
              pill: 'Открыл',
              tone: _PillTone.ok,
            );
          }
          return _StudentRow(
            name: st.name,
            sub: '',
            pill: 'Не открыл',
            tone: _PillTone.off,
          );
        })(),
    ];
  }

  List<_StudentRow> _buildAssignmentStudentRows(
    TeacherGroup? group,
    Topic t,
    ContentItem it,
  ) {
    final s = L10n.of(context);
    final students = group?.students ?? const <GroupStudent>[];
    final byStudentId = {for (final sub in _submissions) sub.studentId: sub};
    final dueText = it.dueAt != null
        ? 'Срок ${s.formatDate(it.dueAt!)}'
        : 'Работа не сдана';

    if (students.isEmpty && _submissions.isNotEmpty) {
      return [
        for (final sub in _submissions)
          _StudentRow(
            name: sub.studentName,
            sub: sub.isGraded
                ? 'Проверено · ${s.formatDateTime(sub.submittedAt)}'
                : 'Сдано ${s.formatDateTime(sub.submittedAt)}',
            pill: sub.isGraded ? '${sub.points} из ${it.maxPoints}' : 'Проверить',
            tone: sub.isGraded ? _PillTone.ok : _PillTone.warn,
            submission: sub.isGraded ? null : sub,
          ),
      ];
    }

    return [
      for (final st in students)
        (() {
          final sub = byStudentId[st.id];
          if (sub != null) {
            return _StudentRow(
              name: st.name,
              sub: sub.isGraded
                  ? 'Проверено · ${s.formatDateTime(sub.submittedAt)}'
                  : 'Сдано ${s.formatDateTime(sub.submittedAt)}',
              pill: sub.isGraded
                  ? '${sub.points} из ${it.maxPoints}'
                  : 'Проверить',
              tone: sub.isGraded ? _PillTone.ok : _PillTone.warn,
              submission: sub,
            );
          }
          return _StudentRow(
            name: st.name,
            sub: dueText,
            pill: 'Не сдано',
            tone: _PillTone.off,
          );
        })(),
    ];
  }

  List<_StudentRow> _buildQuizStudentRows(
    TeacherGroup? group,
    Topic t,
    ContentItem it,
    QuizGroupConfig cfg,
  ) {
    final students = group?.students ?? const <GroupStudent>[];
    if (students.isEmpty) return const [];
    final passed = _progress.submitted;
    final attLabel = cfg.attempts == 0 ? '∞' : '${cfg.attempts}';
    final maxAtt = cfg.attempts == 0 ? 1 : cfg.attempts;
    return [
      for (var i = 0; i < students.length; i++)
        (() {
          final st = students[i];
          final h = _fnv1aHash('${t.id}:${it.id}:${st.name}');
          if (i < passed) {
            final span = (100 - cfg.passPct - 3).clamp(1, 50);
            final pct = (cfg.passPct + 4 + (h % span)).clamp(0, 100);
            return _StudentRow(
              name: st.name,
              sub: 'Сдал · попыток: ${1 + (h % maxAtt)} из $attLabel',
              pill: '$pct%',
              tone: _PillTone.ok,
            );
          }
          if (i == passed) {
            final pct = (cfg.passPct - 8 - (h % 20)).clamp(10, 99);
            return _StudentRow(
              name: st.name,
              sub: 'Не сдал',
              pill: '$pct%',
              tone: _PillTone.warn,
            );
          }
          return _StudentRow(
            name: st.name,
            sub: '',
            pill: 'Не проходил',
            tone: _PillTone.off,
          );
        })(),
    ];
  }

  String _shortTopicDate(String? iso) {
    if (iso == null || iso.isEmpty) return '10.12';
    final p = iso.split('-');
    if (p.length == 3) return '${p[2]}.${p[1]}';
    return '10.12';
  }

  String _visText(ContentItem it, bool scheduled) {
    if (it.status == PublishStatus.draft) return 'Черновик — ученикам не показан';
    if (it.status == PublishStatus.archived) return 'В архиве — ученикам не показан';
    if (scheduled && it.openAt != null) {
      return 'Скрыт от учеников · откроется ${L10n.of(context).formatDate(it.openAt!)}';
    }
    return 'Виден ученикам';
  }

  String _noStatsText(ContentItem it, bool scheduled) {
    if (it.status == PublishStatus.draft) {
      return 'Черновик: ученикам не показан, статистики пока нет.';
    }
    if (it.status == PublishStatus.archived) {
      return 'В архиве: ученикам не показан.';
    }
    if (scheduled && it.openAt != null) {
      return 'Откроется ${L10n.of(context).formatDate(it.openAt!)} — статистика появится после открытия.';
    }
    return 'Статистики пока нет.';
  }

  Widget _statusBadge(BuildContext context, PublishStatus status) => switch (status) {
        PublishStatus.published => EduBadge(
            text: 'Опубликовано',
            backgroundColor: context.successBg,
            foregroundColor: context.successFg,
          ),
        PublishStatus.draft => EduBadge(
            text: 'Черновик',
            backgroundColor: context.warningBg,
            foregroundColor: context.warningFg,
          ),
        PublishStatus.archived => EduBadge(
            text: 'В архиве',
            backgroundColor: context.hairline,
            foregroundColor: context.inkSubtle,
          ),
      };

  Widget _statPill(BuildContext context, String bold, String label) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: context.infoBg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          '$bold $label',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: context.infoFg,
          ),
        ),
      );

  List<Widget> _pointsBullets(BuildContext context, List<String> points) => [
        for (final p in points)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('• ',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: context.infoFg)),
                Expanded(
                  child: Text(p, style: const TextStyle(fontSize: 13)),
                ),
              ],
            ),
          ),
      ];

  IconData _iconForUiType(MaterialUiType t) => switch (t) {
        MaterialUiType.note => Icons.description_outlined,
        MaterialUiType.video => Icons.play_circle_outline,
        MaterialUiType.homework => Icons.assignment_outlined,
        MaterialUiType.quiz => Icons.quiz_outlined,
        MaterialUiType.practice => Icons.edit_note,
        MaterialUiType.pdf => Icons.picture_as_pdf_outlined,
        MaterialUiType.slides => Icons.slideshow_outlined,
        MaterialUiType.audio => Icons.headphones_outlined,
        MaterialUiType.link => Icons.link,
      };
}

// ---------------------------------------------------------------------------
// Просмотр файла внутри приложения (без скачивания)
// ---------------------------------------------------------------------------

class FilePreviewScreen extends StatelessWidget {
  const FilePreviewScreen({
    super.key,
    required this.fileName,
    required this.fileSize,
    required this.parentTitle,
    this.uiType,
  });

  final String fileName;
  final String fileSize;
  final String parentTitle;
  final MaterialUiType? uiType;

  @override
  Widget build(BuildContext context) {
    final appGrad = EduStyle.appBarGradient(context);
    final effectiveType = uiType ??
        (fileName.toLowerCase().endsWith('.csv')
            ? null
            : MaterialUiType.pdf);
    final meta = _computeMockMeta(
      fileName,
      ContentKind.material,
      effectiveType ?? MaterialUiType.pdf,
      fileSize,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
        backgroundColor: Colors.transparent,
        shape: const Border(),
        flexibleSpace: EduGridBackdrop(
          showBottomBorder: false,
          colors: appGrad,
          child: const SizedBox.expand(),
        ),
      ),
      body: Stack(
        children: [
          const EduItemPageBackdrop(),
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              DecoratedBox(
                decoration: EduStyle.cardDecoration(context),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          EduBadge(
                            icon: Icons.visibility_outlined,
                            text: 'Просмотр в приложении',
                            backgroundColor: context.infoBg,
                            foregroundColor: context.infoFg,
                          ),
                          EduBadge(text: fileSize),
                        ],
                      ),
                      const SizedBox(height: 6),
                      EduInfoRow(label: 'Файл', value: fileName),
                      EduInfoRow(label: 'К элементу', value: parentTitle),
                      const EduInfoRow(
                        label: 'Скачивание',
                        value:
                            'Недоступно: файл открывается только внутри приложения',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _ProtoViewer(
                uiType: uiType,
                isCsv: uiType == null,
                title: fileName,
                meta: meta,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.info_outline, size: 15, color: context.inkSubtle),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Содержимое файла показано в прототипе условно.',
                      style: TextStyle(fontSize: 12, color: context.inkSubtle),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Интерактивные просмотрщики (Видео, Аудио, PDF, Слайды, Конспект, Ссылка, CSV)
// ---------------------------------------------------------------------------

class _ProtoViewer extends StatefulWidget {
  const _ProtoViewer({
    required this.uiType,
    required this.title,
    required this.meta,
    this.noteBody,
    this.isCsv = false,
  });

  final MaterialUiType? uiType;
  final String title;
  final _MockMeta meta;
  final String? noteBody;
  final bool isCsv;

  @override
  State<_ProtoViewer> createState() => _ProtoViewerState();
}

class _ProtoViewerState extends State<_ProtoViewer> {
  bool _playing = false;
  int _page = 1;
  int _slide = 1;

  @override
  Widget build(BuildContext context) {
    if (widget.isCsv) return _csvViewer(context);
    return switch (widget.uiType) {
      MaterialUiType.video => _videoViewer(context),
      MaterialUiType.audio => _audioViewer(context),
      MaterialUiType.pdf => _pdfViewer(context),
      MaterialUiType.slides => _slidesViewer(context),
      MaterialUiType.note => _noteViewer(context),
      MaterialUiType.link => _linkViewer(context),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _videoViewer(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      key: const Key('vw-video'),
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _playing = !_playing),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: context.isDark
              ? const Color(0xFF0E231A)
              : const Color(0xFF143527),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _playing ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: _playing ? 0.42 : 0.08,
                minHeight: 4,
                backgroundColor: Colors.white24,
                valueColor: AlwaysStoppedAnimation(cs.primary),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _playing
                        ? 'Идёт воспроизведение (демо)'
                        : 'Нажмите, чтобы смотреть',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
                Text(
                  '${widget.meta.dur} · 720p',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _audioViewer(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      key: const Key('vw-audio'),
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _playing = !_playing),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.infoBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: cs.primary,
              child: Icon(
                _playing ? Icons.pause : Icons.play_arrow,
                color: cs.onPrimary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 30,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 24; i++)
                      Container(
                        width: 3,
                        height: 6 +
                            (_fnv1aHash('${widget.title}$i') % 22).toDouble(),
                        decoration: BoxDecoration(
                          color: (_playing && i < 11)
                              ? cs.primary
                              : cs.primary.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              widget.meta.dur,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: context.infoFg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pdfViewer(BuildContext context) {
    final pages = widget.meta.pages;
    return Container(
      decoration: EduStyle.cardDecoration(context, radius: 14),
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          for (var j = 0; j < 8; j++)
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                margin: EdgeInsets.only(bottom: j == 7 ? 0 : 8),
                height: j == 0 ? 12 : 8,
                width: j == 0
                    ? 150
                    : (j == 4 || j == 7
                        ? 110.0 + (_fnv1aHash('${widget.title}$_page$j') % 50)
                        : double.infinity),
                decoration: BoxDecoration(
                  color: j == 0
                      ? context.infoFg.withValues(alpha: 0.25)
                      : context.hairline,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              IconButton(
                key: const Key('vw-pdf-prev'),
                onPressed: _page > 1 ? () => setState(() => _page--) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  'Страница $_page из $pages',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.inkSubtle),
                ),
              ),
              IconButton(
                key: const Key('vw-pdf-next'),
                onPressed:
                    _page < pages ? () => setState(() => _page++) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _slidesViewer(BuildContext context) {
    final total = widget.meta.slides;
    final titles = [
      ...widget.meta.points,
      'Пример',
      'Разбор задачи',
      'Итоги',
      'Вопросы для самопроверки',
    ];
    return Container(
      decoration: BoxDecoration(
        color: context.infoBg,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titles[(_slide - 1) % titles.length],
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: context.infoFg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _slide == 1
                ? _kMockDesc[MaterialUiType.slides]!
                : 'Тезисы и примеры к слайду $_slide.',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton(
                key: const Key('vw-slide-prev'),
                onPressed: _slide > 1 ? () => setState(() => _slide--) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  'Слайд $_slide из $total',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.infoFg),
                ),
              ),
              IconButton(
                key: const Key('vw-slide-next'),
                onPressed:
                    _slide < total ? () => setState(() => _slide++) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _noteViewer(BuildContext context) {
    final p = widget.meta.points;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: EduStyle.topicHeaderClosedLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: EduStyle.cardBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            p[0],
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            widget.noteBody ??
                'Главное по теме: ${p[1]}, ${p[2]}.\n\nПеред занятием повторите «${p[1]}» и «${p[2]}» — этого хватит, чтобы решить задачи по теме.',
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _linkViewer(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.infoBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.link, size: 18, color: context.infoFg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.meta.url,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.infoFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Внешняя ссылка — открывается в браузере'),
                ),
              );
            },
            icon: const Icon(Icons.open_in_new, size: 17),
            label: const Text('Открыть ссылку'),
          ),
        ],
      ),
    );
  }

  Widget _csvViewer(BuildContext context) {
    const rows = [
      ['Ученик', 'Задача', 'Баллы'],
      ['Алишер Каримов', '1', '5'],
      ['Дилноза Сафарова', '1', '4'],
      ['Фарход Назаров', '2', '3'],
    ];
    return DecoratedBox(
      decoration: EduStyle.cardDecoration(context, radius: 14),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Table(
              border: TableBorder.all(color: context.hairline),
              children: [
                for (var r = 0; r < rows.length; r++)
                  TableRow(
                    decoration: r == 0
                        ? BoxDecoration(color: context.infoBg)
                        : null,
                    children: [
                      for (final cell in rows[r])
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            cell,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: r == 0 ? FontWeight.w700 : null,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Таблица · 3 строки',
                    style: TextStyle(fontSize: 12, color: context.inkSubtle)),
                Text('предпросмотр',
                    style: TextStyle(fontSize: 12, color: context.inkSubtle)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeaderRow extends StatelessWidget {
  const _SectionHeaderRow({required this.title, this.trailing});
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: context.inkSubtle,
            ),
          ),
      ],
    );
  }
}

enum _PillTone { ok, warn, off }

class _StudentRow {
  const _StudentRow({
    required this.name,
    required this.sub,
    required this.pill,
    required this.tone,
    this.submission,
  });

  final String name;
  final String sub;
  final String pill;
  final _PillTone tone;
  final AssignmentSubmission? submission;
}

class _StudentStatusTile extends StatelessWidget {
  const _StudentStatusTile({required this.row, this.onReview});

  final _StudentRow row;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final parts = row.name.split(' ');
    final initials =
        '${parts.first.isNotEmpty ? parts.first[0] : ''}${parts.length > 1 && parts[1].isNotEmpty ? parts[1][0] : ''}';
    final (bg, fg) = switch (row.tone) {
      _PillTone.ok => (context.successBg, context.successFg),
      _PillTone.warn => (context.warningBg, context.warningFg),
      _PillTone.off => (context.hairline, context.inkSubtle),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
        decoration: EduStyle.cardDecoration(context, radius: 14),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            dense: true,
            onTap: onReview,
            leading: CircleAvatar(
              radius: 17,
              backgroundColor: context.infoBg,
              child: Text(
                initials,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: context.infoFg,
                ),
              ),
            ),
            title: Text(
              row.name,
              style:
                  const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            subtitle: row.sub.isNotEmpty
                ? Text(row.sub,
                    style: TextStyle(fontSize: 12, color: context.inkSubtle))
                : null,
            trailing: onReview != null &&
                    row.submission != null &&
                    !row.submission!.isGraded
                ? FilledButton.tonal(
                    onPressed: onReview,
                    child: Text(row.pill),
                  )
                : Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      row.pill,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
