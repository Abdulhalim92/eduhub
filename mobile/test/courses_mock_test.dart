import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/grading/quiz_models.dart';
import 'package:liniya_mobile/data/models/course_models.dart';
import 'package:liniya_mobile/data/repositories/http_edu_repository.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';

void main() {
  late MockEduRepository repo;

  setUp(() => repo = MockEduRepository());

  Future<Course> myCourse(int id) async =>
      (await repo.listMyCourses(teacherId: 1, token: 't')).firstWhere((c) => c.id == id);

  test('создание курса: автор, личный курс, валидация названия', () async {
    final c = await repo.createCourse(
      teacherId: 1,
      authorName: 'Бахтиёр Саидов',
      title: 'Физика 8 класс',
      description: 'Механика',
      subject: 'Физика',
      level: 'intermediate',
      token: 't',
    );
    expect(c.isPersonal, isTrue);
    expect(c.authorName, 'Бахтиёр Саидов');
    expect((await repo.listMyCourses(teacherId: 1, token: 't')).first.id, c.id);
    await expectLater(
      repo.createCourse(
          teacherId: 1, authorName: 'x', title: 'ab', description: '', subject: '', level: 'beginner', token: 't'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );
  });

  test('передача в центр: копия в каталоге центра, оригинал остаётся с бейджем', () async {
    final original = await myCourse(101);
    expect(original.transfers, isEmpty);
    final centerBefore2 = await repo.listCenterCourses(centerId: 2, token: 't');
    final centerBefore1 = await repo.listCenterCourses(centerId: 1, token: 't');

    final updated =
        await repo.transferCourseToCenter(courseId: 101, centerId: 2, token: 't');

    // оригинал у преподавателя остался и получил запись о передаче
    expect(updated.id, 101);
    expect(updated.isPersonal, isTrue);
    expect(updated.transfers.single.centerId, 2);
    expect(updated.transfers.single.centerName, 'Умед Плюс');
    expect(updated.transfers.single.status, TransferStatus.transferred);
    expect((await myCourse(101)).transfers.length, 1);

    // копия появилась в каталоге центра: автор сохранён, статус transferred, ссылка на оригинал
    final centerAfter2 = await repo.listCenterCourses(centerId: 2, token: 't');
    expect(centerAfter2.length, centerBefore2.length + 1);
    final copy = centerAfter2.firstWhere((c) => c.sourceCourseId == 101);
    expect(copy.centerId, 2);
    expect(copy.authorId, original.authorId);
    expect(copy.authorName, original.authorName);
    expect(copy.transferStatus, TransferStatus.transferred);
    expect(copy.id, isNot(original.id));
    expect(updated.transfers.single.centerCourseId, copy.id);

    // материалы скопированы под новыми id; разделы и тесты копия делит с оригиналом («моя копия в центре»)
    expect(copy.materials.length, original.materials.length);
    expect(
        copy.materials.map((m) => m.id).toSet().intersection(original.materials.map((m) => m.id).toSet()),
        isEmpty);
    expect(copy.isMineInCenter, isTrue);
    expect(copy.tests.single.id, original.tests.single.id);

    // другие центры не затронуты
    expect((await repo.listCenterCourses(centerId: 1, token: 't')).length,
        centerBefore1.length);
  });

  test('повторная передача в тот же центр и чужой центр отклоняются', () async {
    await repo.transferCourseToCenter(courseId: 101, centerId: 2, token: 't');
    await expectLater(
      repo.transferCourseToCenter(courseId: 101, centerId: 2, token: 't'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'CONFLICT')),
    );
    await expectLater(
      repo.transferCourseToCenter(courseId: 101, centerId: 99, token: 't'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'FORBIDDEN')),
    );
    await expectLater(
      repo.transferCourseToCenter(courseId: 12345, centerId: 2, token: 't'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND')),
    );
  });

  test('правки оригинала после передачи не меняют копию', () async {
    await repo.transferCourseToCenter(courseId: 101, centerId: 3, token: 't');
    await repo.addCourseMaterial(
        courseId: 101, title: 'Новый', kind: 'pdf', urlOrSize: '1 МБ', token: 't');
    final copy = (await repo.listCenterCourses(centerId: 3, token: 't'))
        .firstWhere((c) => c.sourceCourseId == 101);
    expect(copy.materials.any((m) => m.title == 'Новый'), isFalse);
    expect((await myCourse(101)).materials.any((m) => m.title == 'Новый'), isTrue);
  });

  test('тест курса: валидация (эссе в авто-режиме) и сохранение', () async {
    const essay = QuizQuestion(type: QuizQuestionType.essay, text: 'Почему?');
    await expectLater(
      repo.createCourseTest(
          courseId: 101, title: 'Тест', mode: GradingMode.auto, questions: const [essay], token: 't'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );
    final t = await repo.createCourseTest(
      courseId: 101,
      title: 'Смешанный',
      mode: GradingMode.mixed,
      questions: const [essay],
      token: 't',
    );
    expect((await myCourse(101)).tests.first.id, t.id);
  });

  test('очередь ручной проверки: оценка закрывает попытку и убирает её из очереди', () async {
    final queue = await repo.listPendingReviews(teacherId: 1, token: 't');
    expect(queue.length, 2);
    final first = queue.first;
    expect(first.pendingQuestions, [4]);
    // авточасть: single(1)+multiple(2)+tf(1)+short «Print»(1) = 5 из 8 для первой попытки
    expect(first.score.earned, 500);

    final graded = await repo.gradeManualAnswer(
        submissionId: first.submission.id, questionIndex: 4, points: 3, token: 't');
    expect(graded.score.isFinal, isTrue);
    expect(graded.score.earned, 800);
    expect(graded.score.percent, 100);

    final after = await repo.listPendingReviews(teacherId: 1, token: 't');
    expect(after.length, 1);

    await expectLater(
      repo.gradeManualAnswer(submissionId: after.single.submission.id, questionIndex: 4, points: 4, token: 't'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
    );
    await expectLater(
      repo.gradeManualAnswer(submissionId: after.single.submission.id, questionIndex: 0, points: 1, token: 't'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
      reason: 'авто-вопрос нельзя оценивать вручную',
    );
  });

  test('сдача теста: авто-часть считается сразу, эссе попадает в очередь', () async {
    final test0 = (await myCourse(101)).tests.single;
    final score = await repo.submitQuizAttempt(
      testId: test0.id,
      studentName: 'Фаррух Каримов',
      answers: const [
        QuizAnswer(selected: [1]),
        QuizAnswer(selected: [0, 1]),
        QuizAnswer(boolValue: true),
        QuizAnswer(text: 'print'),
        QuizAnswer(text: 'развёрнутый ответ'),
      ],
      token: 't',
    );
    expect(score.earned, 500);
    expect(score.isFinal, isFalse);
    final queue = await repo.listPendingReviews(teacherId: 1, token: 't');
    expect(queue.any((i) => i.submission.studentName == 'Фаррух Каримов'), isTrue);
  });

  test('API-режим: методы без эндпоинта дают notAvailable', () async {
    final http = HttpEduRepository(baseUrl: 'http://localhost:1');
    addTearDown(http.close);
    await expectLater(
      http.listMyCourses(teacherId: 1, token: 't'),
      throwsA(isA<ApiException>().having((e) => e.isNotAvailable, 'notAvailable', true)),
    );
    await expectLater(
      http.transferCourseToCenter(courseId: 1, centerId: 1, token: 't'),
      throwsA(isA<ApiException>().having((e) => e.isNotAvailable, 'notAvailable', true)),
    );
    await expectLater(
      http.listPendingReviews(teacherId: 1, token: 't'),
      throwsA(isA<ApiException>().having((e) => e.isNotAvailable, 'notAvailable', true)),
    );
  });
}
