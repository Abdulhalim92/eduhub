import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/theme.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/course_models.dart';
import 'package:liniya_mobile/data/models/material_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/course_detail_screen.dart';
import 'package:liniya_mobile/features/teacher/item_detail_screen.dart';
import 'package:liniya_mobile/features/teacher/materials_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppState> _teacherState() async {
  final state = AppState(initialRepository: MockEduRepository());
  await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
  await state.selectMembership(const Membership(
    tenantId: 1,
    tenantName: 'Сино Академия',
    role: 'teacher',
    branchId: 11,
  ));
  return state;
}

Widget _host(AppState state, Widget child) => L10n(
      strings: state.strings,
      child: MaterialApp(
        theme: buildLiniyaTheme(),
        home: child,
      ),
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  Future<void> tallScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('showAddMaterialSheet', () {
    testWidgets('9 типов, возврат по «Тип» и добавление в тему группы',
        (tester) async {
      await tallScreen(tester);
      final app = await _teacherState();
      await tester.pumpWidget(_host(app, MaterialsScreen(appState: app)));
      await tester.pumpAndSettle();

      // У группы 10 по умолчанию выбран курс 101; находим первую тему и открываем меню.
      final topics = await app.materials.topics(groupId: 10);
      final firstTopic = topics.first;

      await tester.tap(find.byKey(ValueKey('topic-menu-${firstTopic.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('topic-menu-add-${firstTopic.id}')));
      await tester.pumpAndSettle();

      // Проверяем все 9 плиток типов.
      for (final type in MaterialUiType.values) {
        expect(find.byKey(ValueKey('am-type-${type.name}')), findsOneWidget);
      }

      // Переходим в конспект и возвращаемся кнопкой «Тип» (am-back).
      await tester.tap(find.byKey(const Key('am-type-note')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('am-text')), findsOneWidget);
      await tester.tap(find.byKey(const Key('am-back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('am-type-homework')), findsOneWidget);

      // Выбираем «Домашнее задание», проверяем валидацию пустого названия.
      await tester.tap(find.byKey(const Key('am-type-homework')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('am-save')));
      await tester.pumpAndSettle();
      expect(find.text('Укажите название'), findsOneWidget);

      await tester.enterText(
          find.byKey(const Key('am-title')), 'Домашнее: генераторы');
      await tester.enterText(
          find.byKey(const Key('am-text')), 'Напишите 3 генератора.');
      await tester.tap(find.byKey(const Key('am-save')));
      await tester.pumpAndSettle();

      expect(find.text('Домашнее: генераторы'), findsOneWidget);
    });

    testWidgets('добавление теста в урок курса через CourseDetailScreen',
        (tester) async {
      await tallScreen(tester);
      final app = await _teacherState();
      final mine = await app.listMyCourses();
      final c101 = mine.firstWhere((c) => c.id == 101);

      await tester.pumpWidget(
        _host(app, CourseDetailScreen(appState: app, course: c101)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add-lesson-item-101-1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('am-type-quiz')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('am-bank')), findsOneWidget);

      await tester.enterText(
          find.byKey(const Key('am-title')), 'Мини-квиз по типам');
      await tester.tap(find.text('Случайные 10'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('am-save')));
      await tester.pumpAndSettle();

      expect(find.text('Мини-квиз по типам'), findsAtLeastNWidgets(1));
      final updated = (await app.listMyCourses()).firstWhere((c) => c.id == 101);
      expect(updated.tests.any((t) => t.title == 'Мини-квиз по типам'), isTrue);
    });
  });

  group('Quiz settings sheets', () {
    testWidgets(
        'showQuizGroupSettingsSheet: даты, попытки, проходной балл и копия для группы',
        (tester) async {
      await tallScreen(tester);
      final app = await _teacherState();
      final mine = await app.listMyCourses();
      final topics10 = await app.materials.topics(groupId: 10);
      late Topic quizTopic;
      late ContentItem quizItem;
      for (final t in topics10) {
        for (final it in t.items) {
          if (it.kind == ContentKind.quiz && it.quizId == 400) {
            quizTopic = t;
            quizItem = it;
            break;
          }
        }
      }

      await tester.pumpWidget(
        _host(
          app,
          ItemDetailScreen.groupItem(
            appState: app,
            topic: quizTopic,
            item: quizItem,
            courses: mine,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // До создания копии отображается бейдж «из курса «...»».
      expect(
        find.text('из курса «Python: от переменных до функций»'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('group-quiz-settings-btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('qz-open-inc')));
      await tester.tap(find.byKey(const Key('qz-close-inc')));
      await tester.tap(find.text('3'));
      await tester.tap(find.text('70%'));
      await tester.pumpAndSettle();

      // Создаём копию для группы и сохраняем.
      await tester.tap(find.byKey(const Key('qz-copy-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('Создана копия теста для группы'), findsOneWidget);
      expect(find.text('Вернуть общий'), findsOneWidget);

      await tester.tap(find.byKey(const Key('qz-save')));
      await tester.pumpAndSettle();

      // После переоткрытия/обновления бейдж меняется на «копия для группы».
      expect(find.text('копия для группы'), findsOneWidget);
      final refreshed = (await app.materials.topics(groupId: 10))
          .firstWhere((t) => t.id == quizTopic.id)
          .items
          .firstWhere((it) => it.id == quizItem.id);
      expect(refreshed.isQuizCopy, isTrue);
      expect(refreshed.quizConfig?.attempts, 3);
      expect(refreshed.quizConfig?.passPct, 70);
    });

    testWidgets(
        'showQuizCourseSettingsSheet: переключение режима набора и список групп',
        (tester) async {
      await tallScreen(tester);
      final app = await _teacherState();
      final mine = await app.listMyCourses();
      final c101 = mine.firstWhere((c) => c.id == 101);
      final c101Test = c101.tests.first;
      final topics10 = await app.materials.topics(groupId: 10);

      await tester.pumpWidget(
        _host(
          app,
          ItemDetailScreen.courseTest(
            appState: app,
            course: c101,
            test: c101Test,
            centerTopics: topics10,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Тест курса'), findsAtLeastNWidgets(1));
      expect(find.text('Примеры вопросов'), findsOneWidget);
      expect(find.text('Группы, где используется'), findsOneWidget);

      await tester.tap(find.byKey(const Key('test-detail-settings')));
      await tester.pumpAndSettle();

      // В шторке виден список групп (без Ink-исключения Material), переключаем режим на «Фиксированный».
      expect(find.textContaining('Python Junior A2 · '), findsAtLeastNWidgets(1));
      await tester.tap(find.text('Фиксированный'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('qc-done')));
      await tester.pumpAndSettle();

      final updated = (await app.listMyCourses())
          .firstWhere((c) => c.id == 101)
          .tests
          .first;
      expect(updated.selectionMode, QuizSelectionMode.fixed);
    });
  });

  group('ItemDetailScreen & FilePreviewScreen', () {
    testWidgets('groupItem и переход во вложение открывает FilePreviewScreen',
        (tester) async {
      await tallScreen(tester);
      final app = await _teacherState();
      final topics = await app.materials.topics(groupId: 10);
      late Topic targetTopic;
      late ContentItem targetItem;
      for (final t in topics) {
        for (final it in t.items) {
          if (it.kind == ContentKind.material &&
              it.format == MaterialFormat.pdf) {
            targetTopic = t;
            targetItem = it;
            break;
          }
        }
      }

      await tester.pumpWidget(
        _host(
          app,
          ItemDetailScreen.groupItem(
            appState: app,
            topic: targetTopic,
            item: targetItem,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Встроенный PDF viewer: переключаем страницу.
      await tester.tap(find.byKey(const Key('vw-pdf-next')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Страница 2 из'), findsOneWidget);

      // Открываем первое вложение -> FilePreviewScreen.
      final attFinder = find.byKey(const Key('att-0'));
      await tester.ensureVisible(attFinder);
      await tester.tap(attFinder);
      await tester.pumpAndSettle();

      expect(
        find.text('Содержимое файла показано в прототипе условно.'),
        findsOneWidget,
      );
    });

    testWidgets('courseItem режим показывает привязку к курсу и вложения',
        (tester) async {
      await tallScreen(tester);
      final app = await _teacherState();
      final mine = await app.listMyCourses();
      final c101 = mine.firstWhere((c) => c.id == 101);
      final lesson = c101.sections.first.lessons.first;
      final lessonItem = lesson.items.first; // video / pdf
      final topics = await app.materials.topics(groupId: 10);

      await tester.pumpWidget(
        _host(
          app,
          ItemDetailScreen.courseItem(
            appState: app,
            course: c101,
            sectionIndex: 0,
            lessonIndex: 0,
            lesson: lesson,
            lessonItem: lessonItem,
            centerTopics: topics,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Материал · PDF'), findsOneWidget);
      expect(
        find.text('Раздел 1. Основы языка · Урок 1. Переменные и типы'),
        findsOneWidget,
      );
      expect(find.textContaining('Python: от переменных до функций'), findsAtLeastNWidgets(1));
      expect(find.byKey(const Key('att-0')), findsOneWidget);
    });
  });

  group('CourseDetailScreen', () {
    testWidgets(
        'добавление раздела, урока, передача в центр и блок «Похожие курсы»',
        (tester) async {
      await tallScreen(tester);
      final app = await _teacherState();
      final mine = await app.listMyCourses();
      final c101 = mine.firstWhere((c) => c.id == 101);

      await tester.pumpWidget(
        _host(app, CourseDetailScreen(appState: app, course: c101)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('courseDetailCover')), findsOneWidget);
      expect(find.byKey(const Key('course-attach-btn')), findsOneWidget);
      expect(find.text('Похожие курсы'), findsOneWidget);

      // Добавляем раздел.
      await tester.tap(find.byKey(const Key('add-section-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('as-title')), 'Повторение');
      await tester.tap(find.byKey(const Key('as-save')));
      await tester.pumpAndSettle();
      expect(find.text('Повторение'), findsOneWidget);

      // Добавляем урок в первый раздел.
      await tester.tap(find.byKey(const Key('add-lesson-sec-101-1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('al-title')), 'Исключения');
      await tester.enterText(find.byKey(const Key('al-dur')), '50');
      await tester.tap(find.byKey(const Key('al-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Исключения'), findsAtLeastNWidgets(1));

      // Передача в другой центр через radio sheet.
      await tester.tap(find.byKey(const Key('course-transfer-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Умед Плюс').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('transfer-confirm-btn')));
      await tester.pumpAndSettle();

      expect(find.text('передан в центр Умед Плюс'), findsOneWidget);
    });
  });

  group('MaterialsScreen prototype states', () {
    testWidgets(
        'баннер курса с меню, заглушка no-course, пустой курс и пустой урок, сброс группы при смене центра',
        (tester) async {
      await tallScreen(tester);
      final app = await _teacherState();
      await tester.pumpWidget(_host(app, MaterialsScreen(appState: app)));
      await tester.pumpAndSettle();

      // 1. Баннер курса на группе 10 и открепление через меню.
      expect(find.byKey(const Key('group-course-banner')), findsOneWidget);
      await tester.tap(find.byKey(const Key('group-course-banner-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Открыть курс'), findsOneWidget);
      expect(find.text('Заменить курс'), findsOneWidget);
      await tester.tap(find.text('Открепить курс'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmDetach')));
      await tester.pumpAndSettle();

      // После открепления появляется карточка «Курс не привязан».
      expect(find.byKey(const Key('no-course-attach-btn')), findsOneWidget);

      // 2. Создаём пустой курс и прикрепляем его к группе 10 -> заглушка empty-course.
      final emptyCourse = await app.createCourse(
        title: 'Алгоритмы с нуля',
        description: 'Пустой курс для проверки',
        subject: 'Информатика',
        level: 'beginner',
      );
      await app.setGroupCourse(groupId: 10, courseId: emptyCourse.id);
      await tester.tap(find.byKey(const Key('materials-group-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group-opt-10')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('empty-course-open-btn')), findsOneWidget);

      // 3. Добавляем раздел и пустой урок без элементов -> в ленте группы видна заглушка пустого урока.
      final sec = await app.addCourseSection(
        courseId: emptyCourse.id,
        title: 'Введение',
      );
      await app.addCourseLesson(
        courseId: emptyCourse.id,
        sectionId: sec.id,
        title: 'Старт курса',
        dur: '40 мин',
      );
      await tester.tap(find.byKey(const Key('materials-group-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group-opt-10')));
      await tester.pumpAndSettle();

      expect(
        find.text('В уроке пока нет материалов — добавьте через «⋯»'),
        findsOneWidget,
      );

      // 4. Смена центра на центр 2 сбрасывает выбранную группу на первую группу центра 2 (id=20),
      // а выбор группы 21 (без курса) показывает «Курс не привязан».
      await app.switchTeacherCenter(2);
      await tester.pumpAndSettle();

      expect(find.text('Робототехника Arduino'), findsOneWidget);

      await tester.tap(find.byKey(const Key('materials-group-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group-opt-21')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('no-course-attach-btn')), findsOneWidget);
    });
  });
}
