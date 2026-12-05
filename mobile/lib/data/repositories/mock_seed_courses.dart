import '../../core/grading/quiz_models.dart';
import '../models/course_models.dart';

QuizQuestion _single(String t, List<String> o, int c, {int points = 1}) =>
    QuizQuestion(type: QuizQuestionType.single, text: t, options: o, correctIndexes: [c], points: points);

QuizQuestion _multi(String t, List<String> o, List<int> c, {int points = 2}) =>
    QuizQuestion(type: QuizQuestionType.multiple, text: t, options: o, correctIndexes: c, points: points);

QuizQuestion _bool(String t, bool v) =>
    QuizQuestion(type: QuizQuestionType.trueFalse, text: t, correctBool: v);

QuizQuestion _match(String t, List<MatchPair> p) =>
    QuizQuestion(type: QuizQuestionType.matching, text: t, pairs: p, points: 2);

QuizQuestion _short(String t, List<String> a) =>
    QuizQuestion(type: QuizQuestionType.shortAnswer, text: t, acceptedAnswers: a);

QuizQuestion _essay(String t) =>
    QuizQuestion(type: QuizQuestionType.essay, text: t, points: 3);

/// Личные курсы преподавателя с тестами из всех шести типов вопросов
/// (один ответ, несколько, верно/неверно, соответствие, короткий ответ, эссе).
List<Course> buildSeedCourses(DateTime now, String authorName, int authorId) {
  Course course(int id, String title, String subject, String level,
          String description, CourseTest test, int ageDays) =>
      Course(
        id: id,
        title: title,
        description: description,
        subject: subject,
        level: level,
        authorId: authorId,
        authorName: authorName,
        createdAt: now.subtract(Duration(days: ageDays)),
        tests: [test],
      );

  return [
    course(
      101, 'Python: от переменных до функций', 'Информатика', 'beginner',
      'Базовый курс для подростков: синтаксис, циклы, списки, функции.',
      CourseTest(id: 601, courseId: 101, title: 'Python: переменные, циклы и функции', mode: GradingMode.mixed, questions: [
        _single('Какая функция выводит текст на экран?', ['echo()', 'print()', 'write()'], 1),
        _multi('Какие из перечисленных — типы данных Python?', ['int', 'str', 'loop', 'list'], [0, 1, 3]),
        _bool('Функция, не вызвавшая return, возвращает None.', true),
        _match('Сопоставьте операторы с назначением', const [MatchPair('for', 'перебор элементов'), MatchPair('while', 'цикл по условию'), MatchPair('def', 'объявление функции')]),
        _short('Как называется тип значения 3.14?', ['float']),
        _essay('Объясните разницу между списком и словарём на примере.'),
      ]),
      60,
    ),
    course(
      102, 'Математика: уравнения и функции', 'Математика', 'intermediate',
      'Линейные и квадратные уравнения, функции и графики; подготовка к НЦТ.',
      CourseTest(id: 602, courseId: 102, title: 'Математика: уравнения и функции', mode: GradingMode.mixed, questions: [
        _single('Чему равен дискриминант уравнения x² − 5x + 6 = 0?', ['1', '5', '25'], 0),
        _multi('Какие числа — корни x² − 5x + 6 = 0?', ['1', '2', '3', '6'], [1, 2]),
        _bool('Если D < 0, уравнение не имеет действительных корней.', true),
        _match('Сопоставьте функции и графики', const [MatchPair('y = x²', 'парабола'), MatchPair('y = 2x − 3', 'прямая'), MatchPair('y = 1/x', 'гипербола')]),
        _short('Сколько корней у уравнения x² = 0?', ['1', 'один', 'одно']),
        _essay('Опишите алгоритм решения квадратного уравнения через дискриминант.'),
      ]),
      55,
    ),
    course(
      103, 'English: grammar and reading', 'Английский язык', 'intermediate',
      'Грамматика уровней A2–B2 и работа с текстом.',
      CourseTest(id: 603, courseId: 103, title: 'English: grammar check', mode: GradingMode.mixed, questions: [
        _single('Choose the correct form: She ___ to school every day.', ['go', 'goes', 'going'], 1),
        _multi('Which verbs are irregular?', ['go', 'play', 'buy', 'watch'], [0, 2]),
        _bool('"Have you ever been to Khujand?" uses Present Perfect.', true),
        _match('Match the word with its meaning', const [MatchPair('borrow', 'take and return later'), MatchPair('lend', 'give and expect back'), MatchPair('steal', 'take without permission')]),
        _short('Past Simple of "write"', ['wrote']),
        _essay('Write 5 sentences about your last weekend.'),
      ]),
      50,
    ),
    course(
      104, 'Русский язык: орфография и грамматика', 'Русский язык', 'beginner',
      'Орфография, части речи и пунктуация простого предложения.',
      CourseTest(id: 604, courseId: 104, title: 'Русский язык: орфография и части речи', mode: GradingMode.mixed, questions: [
        _single('В каком слове пишется буква «о» в корне?', ['г…рода', 'к…ровы', 'л…сной'], 1),
        _multi('Какие слова — имена существительные?', ['книга', 'красивый', 'бег', 'читать'], [0, 2]),
        _bool('Прилагательное согласуется с существительным в роде, числе и падеже.', true),
        _match('Сопоставьте часть речи и вопрос', const [MatchPair('существительное', 'кто? что?'), MatchPair('прилагательное', 'какой?'), MatchPair('глагол', 'что делать?')]),
        _short('Какой частью речи является слово «быстро»?', ['наречие']),
        _essay('Напишите описание своей комнаты (6–8 предложений).'),
      ]),
      45,
    ),
    course(
      105, 'Шахматы: тактика и эндшпиль', 'Шахматы', 'beginner',
      'Основные тактические приёмы и простые эндшпили.',
      CourseTest(id: 605, courseId: 105, title: 'Шахматы: тактика и эндшпиль', mode: GradingMode.mixed, questions: [
        _single('Сколько очков в среднем стоит ладья?', ['3', '5', '9'], 1),
        _multi('Какие фигуры ходят по диагонали?', ['слон', 'ладья', 'ферзь', 'конь'], [0, 2]),
        _bool('Рокировка допустима, если король находится под шахом.', false),
        _match('Сопоставьте приём и описание', const [MatchPair('вилка', 'одна фигура атакует две'), MatchPair('связка', 'фигура не может уйти с линии'), MatchPair('мат', 'король под шахом без защиты')]),
        _short('Как называется ничья из-за отсутствия ходов без шаха?', ['пат']),
        _essay('Опишите три принципа игры в дебюте.'),
      ]),
      40,
    ),
    course(
      106, 'Робототехника: Arduino', 'Робототехника', 'beginner',
      'Знакомство с платой Arduino, датчиками и моторами.',
      CourseTest(id: 606, courseId: 106, title: 'Робототехника: Arduino и датчики', mode: GradingMode.mixed, questions: [
        _single('Какая функция в Arduino выполняется один раз при запуске?', ['loop()', 'setup()', 'main()'], 1),
        _multi('Что относится к датчикам?', ['ультразвуковой дальномер', 'сервопривод', 'датчик света', 'светодиод'], [0, 2]),
        _bool('Светодиод нужно подключать через резистор.', true),
        _match('Сопоставьте компонент и назначение', const [MatchPair('сервопривод', 'поворот на заданный угол'), MatchPair('дальномер', 'измерение расстояния'), MatchPair('кнопка', 'ввод сигнала от человека')]),
        _short('Как называется среда программирования для Arduino?', ['arduino ide', 'ide']),
        _essay('Опишите алгоритм робота, который объезжает препятствия.'),
      ]),
      35,
    ),
  ];
}
