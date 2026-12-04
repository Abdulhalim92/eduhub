import '../models/journal_models.dart';
import 'mock_seed_groups.dart';

TestQuestion _q(String text, List<String> options, int correct) =>
    TestQuestion(text: text, options: options, correct: correct);

/// Мини-тесты групп (по одному на каждую новую группу, идентификаторы от 100).
Map<int, List<TeacherTest>> buildSeedGroupTests(
    Map<int, List<TestQuestion>> bySubject) {
  final out = <int, List<TeacherTest>>{};
  var id = 100;
  for (final spec in seedGroupSpecs) {
    if (spec.existing && spec.id != 20 && spec.id != 30) continue;
    final qs = bySubject[spec.subject.index];
    if (qs == null) continue;
    out.putIfAbsent(spec.centerId, () => []).add(TeacherTest(
          id: ++id,
          groupId: spec.id,
          title: 'Мини-тест: ${spec.course}',
          timeLimitMin: 10 + spec.id % 3 * 5,
          questions: qs,
        ));
  }
  return out;
}

/// Вопросы по предметам (индекс — SeedSubject.index).
Map<int, List<TestQuestion>> seedSubjectQuestions() => {
      SeedSubject.python.index: [
        _q('Какой цикл выполняется, пока условие истинно?', ['for', 'while', 'def'], 1),
        _q('Как получить длину списка a?', ['a.size', 'len(a)', 'count(a)'], 1),
      ],
      SeedSubject.web.index: [
        _q('Какой тег задаёт основной заголовок страницы?', ['<h1>', '<p>', '<div>'], 0),
        _q('Какое свойство включает flexbox?', ['display: flex', 'float: left', 'position: flex'], 0),
      ],
      SeedSubject.math.index: [
        _q('Чему равен дискриминант x² − 4x + 4 = 0?', ['0', '4', '16'], 0),
        _q('Сколько процентов составляет 15 от 60?', ['15%', '20%', '25%'], 2),
      ],
      SeedSubject.english.index: [
        _q('Choose the correct form: They ___ football yesterday.', ['play', 'played', 'plays'], 1),
        _q('Which word is a noun?', ['quickly', 'happiness', 'run'], 1),
      ],
      SeedSubject.russian.index: [
        _q('Какая часть речи отвечает на вопрос «что делать?»', ['глагол', 'существительное', 'наречие'], 0),
        _q('В каком слове пишется «е» в корне?', ['з…лёный', 'в…сна', 'л…са'], 0),
      ],
      SeedSubject.admission.index: [
        _q('Чему равна сумма углов треугольника?', ['90°', '180°', '360°'], 1),
        _q('Скорость 36 км/ч в м/с равна', ['5', '10', '20'], 1),
      ],
      SeedSubject.chess.index: [
        _q('Как ходит слон?', ['по прямой', 'по диагонали', 'буквой Г'], 1),
        _q('Сколько клеток на шахматной доске?', ['48', '64', '81'], 1),
      ],
      SeedSubject.robotics.index: [
        _q('Какая функция Arduino выполняется циклически?', ['setup()', 'loop()', 'start()'], 1),
        _q('Для чего нужен резистор у светодиода?', ['ограничить ток', 'увеличить яркость', 'охладить'], 0),
      ],
    };
