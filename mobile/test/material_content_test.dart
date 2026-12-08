import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/materials/file_picking.dart';
import 'package:liniya_mobile/core/materials/material_content_logic.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/material_content_models.dart';
import 'package:liniya_mobile/data/models/material_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/material_detail_screen.dart';
import 'package:liniya_mobile/features/teacher/material_edit_screen.dart';
import 'package:liniya_mobile/features/teacher/note_view.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

MaterialEdit edit({
  String title = 'Конспект: циклы',
  MaterialFormat format = MaterialFormat.note,
  String url = '',
  String body = '# Тема\n- пункт',
  String description = '',
  PublishStatus status = PublishStatus.draft,
  int topicId = 1,
}) =>
    MaterialEdit(
      title: title,
      format: format,
      url: url,
      content: MaterialContent(body: body, description: description),
      status: status,
      topicId: topicId,
    );

class _NoContentRepo extends MockEduRepository {
  @override
  Future<MaterialDetail> getMaterialContent(
          {required int centerId,
          required int itemId,
          required String token}) async =>
      throw ApiException.notAvailable('материалы');
}

void main() {
  group('разбор конспекта', () {
    test('заголовки, списки, абзацы и жирный', () {
      final b = parseNote('# Один\n\n## Два\n### Три\n- пункт **важно**\n* ещё\n• и ещё\nТекст');
      expect(b.map((e) => e.kind), [
        NoteBlockKind.heading,
        NoteBlockKind.heading,
        NoteBlockKind.heading,
        NoteBlockKind.bullet,
        NoteBlockKind.bullet,
        NoteBlockKind.bullet,
        NoteBlockKind.paragraph,
      ]);
      expect(b.take(3).map((e) => e.level), [1, 2, 3]);
      expect(b[3].spans, [
        const NoteSpan('пункт '),
        const NoteSpan('важно', bold: true),
      ]);
      expect(b[3].plain, 'пункт важно');
    });

    test('непарный ** остаётся текстом, пустые строки пропускаются', () {
      expect(parseInline('a **b'), [const NoteSpan('a **b')]);
      expect(parseInline('**a** и **b** и **c'), [
        const NoteSpan('a', bold: true),
        const NoteSpan(' и '),
        const NoteSpan('b', bold: true),
        const NoteSpan(' и **c'),
      ]);
      expect(parseNote('  \n\n#   \n-  \n'), isEmpty);
      expect(parseNote('#без пробела').single.kind, NoteBlockKind.paragraph);
    });

    test('разметка не исполняется как код: угловые скобки остаются текстом', () {
      final b = parseNote('<script>alert(1)</script> **x**');
      expect(b.single.plain, '<script>alert(1)</script> x');
    });

    test('кнопки панели: жирный, список, заголовок', () {
      var r = toggleBold('привет мир', 0, 6);
      expect(r.text, '**привет** мир');
      expect(toggleBold(r.text, r.start, r.end).text, 'привет мир');
      r = toggleBold('ab', 1, 1);
      expect(r.text, 'a****b');
      expect(r.start, 3);
      r = toggleBullet('один\nдва', 0, 8);
      expect(r.text, '- один\n- два');
      expect(toggleBullet(r.text, 0, r.text.length).text, 'один\nдва');
      r = toggleHeading('Тема', 2, 2);
      expect(r.text, '# Тема');
      r = toggleHeading(r.text, r.start, r.end);
      expect(r.text, '## Тема');
      expect(toggleHeading(r.text, r.start, r.end).text, 'Тема');
    });
  });

  group('проверка полей', () {
    test('название 3–120 символов, ссылка http(s), файл без пути', () {
      expect(validateMaterialEdit(edit()), isEmpty);
      expect(
          validateMaterialEdit(edit(title: 'ab'))[MaterialField.title],
          MaterialIssue.titleLength);
      expect(
          validateMaterialEdit(edit(title: 'я' * 121))[MaterialField.title],
          MaterialIssue.titleLength);
      expect(
          validateMaterialEdit(edit(format: MaterialFormat.link))[MaterialField.url],
          MaterialIssue.urlRequired);
      expect(
          validateMaterialEdit(
              edit(format: MaterialFormat.video, url: 'ftp://x.org/a'))[MaterialField.url],
          MaterialIssue.urlInvalid);
      expect(
          validateMaterialEdit(
              edit(format: MaterialFormat.link, url: 'https://example.org/a')),
          isEmpty);
      expect(
          validateMaterialEdit(edit(format: MaterialFormat.pdf))[MaterialField.url],
          MaterialIssue.fileRequired);
      expect(
          validateMaterialEdit(
              edit(format: MaterialFormat.pdf, url: '../a.pdf'))[MaterialField.url],
          MaterialIssue.fileNameInvalid);
      expect(
          validateMaterialEdit(edit(format: MaterialFormat.pdf, url: 'a.pdf')),
          isEmpty);
      expect(validateMaterialEdit(edit(body: '  '))[MaterialField.body],
          MaterialIssue.bodyRequired);
      expect(validateMaterialEdit(edit(body: 'x' * 20001))[MaterialField.body],
          MaterialIssue.bodyTooLong);
      expect(
          validateMaterialEdit(edit(description: 'x' * 1001))[MaterialField.description],
          MaterialIssue.descriptionTooLong);
    });

    test('каждая причина имеет локализованное сообщение на трёх языках', () {
      for (final l in AppLocale.values) {
        final s = AppStrings(l);
        for (final i in MaterialIssue.values) {
          expect(s.materialIssue(i.name), isNot(s.fieldRequired),
              reason: '${l.code}/${i.name}');
        }
      }
    });
  });

  group('версии: логика', () {
    MaterialVersion v(int n) => MaterialVersion(
        number: n,
        savedAt: DateTime(2026, 1, n),
        author: 'a',
        snapshot: edit().snapshot);

    test('новые первыми, не больше 10, номер не переиспользуется', () {
      var list = <MaterialVersion>[];
      for (var n = 1; n <= 12; n++) {
        expect(nextVersionNumber(list), n);
        list = appendVersion(list, v(n));
      }
      expect(list.length, maxMaterialVersions);
      expect(list.first.number, 12);
      expect(list.last.number, 3);
    });

    test('changedFields различает правки', () {
      final a = edit();
      expect(changedFields(a, a), isEmpty);
      expect(
          changedFields(
              a,
              a.copyWith(
                  title: 'Другое', status: PublishStatus.published, topicId: 2)),
          ['title', 'status', 'topic']);
      expect(
          changedFields(a, a.copyWith(content: a.content.copyWith(body: 'z'))),
          ['body']);
    });
  });

  group('MockEduRepository: содержимое и версии', () {
    late MockEduRepository repo;
    late int noteId;
    late int topicId;
    setUp(() async {
      repo = MockEduRepository();
      final topics = await repo.listTopics(centerId: 1, token: 't');
      topicId = topics.first.id;
      final created = await repo.saveContentItem(
        centerId: 1,
        item: ContentItem(
            id: 0,
            topicId: topicId,
            kind: ContentKind.material,
            title: 'Конспект: тест',
            format: MaterialFormat.note),
        token: 't',
      );
      noteId = created.id;
    });

    Future<MaterialDetail> detail() =>
        repo.getMaterialContent(centerId: 1, itemId: noteId, token: 't');

    test('первое обращение: версия 1, содержимое по умолчанию детерминировано',
        () async {
      final d = await detail();
      expect(d.versionNumber, 1);
      expect(d.content.body, isNotEmpty);
      final again = MockEduRepository();
      final t2 = await again.listTopics(centerId: 1, token: 't');
      final c2 = await again.saveContentItem(
        centerId: 1,
        item: ContentItem(
            id: 0,
            topicId: t2.first.id,
            kind: ContentKind.material,
            title: 'Конспект: тест',
            format: MaterialFormat.note),
        token: 't',
      );
      final d2 = await again.getMaterialContent(
          centerId: 1, itemId: c2.id, token: 't');
      expect(d2.content.body, d.content.body,
          reason: 'без случайности: одинаковые данные при одинаковом id');
    });

    test('сохранение создаёт версию; без изменений версия не создаётся',
        () async {
      final d = await detail();
      final base = MaterialEdit.fromItem(d.item, d.content);
      final same = await repo.saveMaterialContent(
          centerId: 1, itemId: noteId, edit: base, token: 't');
      expect(same.number, 1, reason: 'без изменений возвращается текущая');
      final v2 = await repo.saveMaterialContent(
          centerId: 1,
          itemId: noteId,
          edit: base.copyWith(
              title: '  Новое название  ',
              content: base.content.copyWith(body: '# Новое'),
              note: 'правка'),
          token: 't');
      expect(v2.number, 2);
      expect(v2.changed, ['title', 'body']);
      expect(v2.note, 'правка');
      expect(v2.snapshot.title, 'Новое название');
      final d2 = await detail();
      expect(d2.item.title, 'Новое название');
      expect(d2.versionNumber, 2);
      final list = await repo.listMaterialVersions(
          centerId: 1, itemId: noteId, token: 't');
      expect(list.map((e) => e.number), [2, 1]);
    });

    test('хранятся 10 последних, номера растут дальше', () async {
      var d = await detail();
      for (var n = 0; n < 12; n++) {
        final base = MaterialEdit.fromItem(d.item, d.content);
        await repo.saveMaterialContent(
            centerId: 1,
            itemId: noteId,
            edit: base.copyWith(
                content: base.content.copyWith(body: '# Версия $n')),
            token: 't');
        d = await detail();
      }
      final list = await repo.listMaterialVersions(
          centerId: 1, itemId: noteId, token: 't');
      expect(list.length, 10);
      expect(list.first.number, 13);
      expect(list.last.number, 4);
    });

    test('восстановление создаёт новую версию и не трогает статус и тему',
        () async {
      var d = await detail();
      final original = d.content.body;
      var base = MaterialEdit.fromItem(d.item, d.content);
      await repo.saveMaterialContent(
          centerId: 1,
          itemId: noteId,
          edit: base.copyWith(
              content: base.content.copyWith(body: '# Другой'),
              status: PublishStatus.published),
          token: 't');
      final r = await repo.restoreMaterialVersion(
          centerId: 1, itemId: noteId, versionNumber: 1, token: 't');
      expect(r.number, 3);
      expect(r.restoredFrom, 1);
      d = await detail();
      expect(d.content.body, original);
      expect(d.item.status, PublishStatus.published,
          reason: 'статус не откатывается');
      expect(d.versionNumber, 3);
      await expectLater(
          repo.restoreMaterialVersion(
              centerId: 1, itemId: noteId, versionNumber: 3, token: 't'),
          throwsA(isA<ApiException>()
              .having((e) => e.code, 'code', 'VALIDATION')),
          reason: 'текущая версия не восстанавливается');
      await expectLater(
          repo.restoreMaterialVersion(
              centerId: 1, itemId: noteId, versionNumber: 99, token: 't'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND')));
    });

    test('перенос в другую тему и ошибки проверки с полями', () async {
      final topics = await repo.listTopics(centerId: 1, token: 't');
      final other = topics.firstWhere((t) => t.id != topicId);
      final d = await detail();
      final base = MaterialEdit.fromItem(d.item, d.content);
      final v = await repo.saveMaterialContent(
          centerId: 1,
          itemId: noteId,
          edit: base.copyWith(topicId: other.id),
          token: 't');
      expect(v.changed, ['topic']);
      expect((await detail()).topic.id, other.id);
      await expectLater(
          repo.saveMaterialContent(
              centerId: 1,
              itemId: noteId,
              edit: base.copyWith(title: 'a'),
              token: 't'),
          throwsA(isA<ApiException>().having(
              (e) => e.fields.keys, 'fields', contains('title'))));
      await expectLater(
          repo.getMaterialContent(centerId: 1, itemId: 999999, token: 't'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND')));
    });

    test('дубликат копирует содержимое, история копии начинается с 1', () async {
      final d = await detail();
      final base = MaterialEdit.fromItem(d.item, d.content);
      await repo.saveMaterialContent(
          centerId: 1,
          itemId: noteId,
          edit: base.copyWith(content: base.content.copyWith(body: '# Свой')),
          token: 't');
      final copy = await repo.duplicateContentItem(
          centerId: 1, itemId: noteId, copySuffix: '(копия)', token: 't');
      final cd = await repo.getMaterialContent(
          centerId: 1, itemId: copy.id, token: 't');
      expect(cd.content.body, '# Свой');
      expect(cd.versionNumber, 1);
    });
  });

  group('экраны (mock)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
    });

    Future<AppState> teacher([MockEduRepository? repo]) async {
      final state = AppState(initialRepository: repo);
      await state.verifyOtp(
          MockEduRepository.demoPhone, MockEduRepository.demoOtp);
      await state.selectMembership(const Membership(
          tenantId: 1,
          tenantName: 'Сино Академия',
          role: 'teacher',
          branchId: 11));
      return state;
    }

    Widget host(AppState s, Widget child) => MaterialApp(
        builder: (_, w) => L10n(strings: s.strings, child: w!), home: child);

    void big(WidgetTester tester) {
      tester.view.physicalSize = const Size(700, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<int> createItem(AppState s, MaterialFormat f,
        {String title = 'Конспект: экран', String url = ''}) async {
      final topics = await s.materials.topics();
      final it = await s.materials.saveItem(ContentItem(
          id: 0,
          topicId: topics.first.id,
          kind: ContentKind.material,
          title: title,
          format: f,
          url: url));
      return it.id;
    }

    testWidgets('конспект отображается с форматированием', (tester) async {
      big(tester);
      final state = await teacher();
      final id = await createItem(state, MaterialFormat.note);
      await tester.pumpWidget(
          host(state, MaterialDetailScreen(appState: state, itemId: id)));
      await tester.pumpAndSettle();
      expect(find.byType(NoteView), findsOneWidget);
      expect(find.byKey(const Key('material-version-info')), findsOneWidget);
      expect(find.textContaining('Версия 1'), findsWidgets);
      expect(find.text('Фируза Рахмонова', findRichText: true), findsNothing);
      expect(find.textContaining('Фируза Рахмонова'), findsOneWidget);
    });

    testWidgets('ссылка: копирование в буфер, файл: просмотр содержимого и PDF',
        (tester) async {
      big(tester);
      final state = await teacher();
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      final link = await createItem(state, MaterialFormat.link,
          title: 'Шпаргалка', url: 'https://example.org/x');
      await tester.pumpWidget(
          host(state, MaterialDetailScreen(appState: state, itemId: link)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('link-card')), findsOneWidget);
      await tester.tap(find.byKey(const Key('material-copy')));
      await tester.pumpAndSettle();
      expect(copied, 'https://example.org/x');
      expect(find.text('Скопировано'), findsOneWidget);

      final pdf = await createItem(state, MaterialFormat.pdf,
          title: 'Учебник', url: 'book.pdf');
      await tester.pumpWidget(
          host(state, MaterialDetailScreen(key: ValueKey(pdf), appState: state, itemId: pdf)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('file-card')), findsNothing);
      expect(find.byKey(const Key('open-content-pdf')), findsOneWidget);
      expect(find.text('Учебник'), findsWidgets);
    });

    testWidgets('правка: выход с несохранёнными изменениями требует подтверждения',
        (tester) async {
      big(tester);
      final state = await teacher();
      final id = await createItem(state, MaterialFormat.note);
      final d = await state.materials.detail(id);
      await tester.pumpWidget(host(
          state,
          Builder(
              builder: (ctx) => Scaffold(
                  body: TextButton(
                      onPressed: () => Navigator.of(ctx).push(
                          MaterialPageRoute<void>(
                              builder: (_) => MaterialEditScreen(
                                  appState: state, detail: d))),
                      child: const Text('open'))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // Без правок закрывается сразу.
      await tester.tap(find.byKey(const Key('material-edit-close')));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('edit-title')), 'Новое имя');
      await tester.pump();
      await tester.tap(find.byKey(const Key('material-edit-close')));
      await tester.pumpAndSettle();
      expect(find.text('Выйти без сохранения?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('unsaved-stay')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('edit-title')), findsOneWidget,
          reason: 'остались в редакторе');

      // Системная «Назад» тоже спрашивает.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Выйти без сохранения?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('unsaved-leave')));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect((await state.materials.detail(id)).item.title, isNot('Новое имя'),
          reason: 'без сохранения ничего не записано');
    });

    testWidgets('правка: проверка, панель, сохранение создаёт версию, история и восстановление',
        (tester) async {
      big(tester);
      final state = await teacher();
      final id = await createItem(state, MaterialFormat.note);
      await tester.pumpWidget(
          host(state, MaterialDetailScreen(appState: state, itemId: id)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('material-detail-edit')));
      await tester.pumpAndSettle();

      // Некорректное название: сообщение, версия не создана.
      await tester.enterText(find.byKey(const Key('edit-title')), 'ab');
      await tester.pump();
      await tester.tap(find.byKey(const Key('material-edit-save')));
      await tester.pumpAndSettle();
      expect(find.text('Название — от 3 до 120 символов'), findsOneWidget);
      expect((await state.materials.versions(id)).length, 1);

      // Панель: заголовок в начале строки.
      await tester.enterText(find.byKey(const Key('edit-title')), 'Хорошее имя');
      await tester.tap(find.byKey(const Key('note-body-field')));
      await tester.enterText(find.byKey(const Key('note-body-field')), 'Абзац');
      await tester.tap(find.byKey(const Key('tb-heading')));
      await tester.pump();
      final field =
          tester.widget<TextField>(find.byKey(const Key('note-body-field')));
      expect(field.controller!.text.startsWith('# '), true);
      await tester.enterText(find.byKey(const Key('edit-note')), 'правка теста');
      await tester.tap(find.byKey(const Key('material-edit-save')));
      await tester.pumpAndSettle();

      expect(find.text('Материал сохранён (версия 2)'), findsOneWidget);
      expect(find.text('Хорошее имя'), findsWidgets);
      final versions = await state.materials.versions(id);
      expect(versions.first.note, 'правка теста');

      // История и восстановление версии 1.
      await tester.tap(find.byKey(const Key('material-detail-history')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('version-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('restore-2')), findsNothing,
          reason: 'текущая версия не восстанавливается');
      await tester.tap(find.byKey(const ValueKey('restore-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('restore-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Восстановлена версия 1'), findsWidgets);
      final after = await state.materials.versions(id);
      expect(after.first.number, 3);
      expect(after.first.restoredFrom, 1);
      expect(find.byKey(const ValueKey('version-3')), findsOneWidget);
    });

    testWidgets('выбор файла подставляет имя и размер без чтения содержимого',
        (tester) async {
      big(tester);
      final state = await teacher();
      final id = await createItem(state, MaterialFormat.pdf,
          title: 'Учебник', url: 'old.pdf');
      final d = await state.materials.detail(id);
      await tester.pumpWidget(host(
          state,
          MaterialEditScreen(
              appState: state,
              detail: d,
              pickFile: (f) async =>
                  const PickedFileInfo(name: 'new.pdf', sizeBytes: 2 * 1024 * 1024))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-pick-file')));
      await tester.pumpAndSettle();
      expect(find.text('new.pdf'), findsOneWidget);
      expect(find.text('2.0 МБ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('material-edit-save')));
      await tester.pumpAndSettle();
      expect((await state.materials.detail(id)).item.url, 'new.pdf');
    });

    testWidgets('API без эндпоинта: состояние «в разработке на сервере»',
        (tester) async {
      big(tester);
      final state = await teacher(_NoContentRepo());
      await tester.pumpWidget(
          host(state, MaterialDetailScreen(appState: state, itemId: 1)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('material-not-available')), findsOneWidget);
      expect(find.text(state.strings.featureNotAvailable), findsOneWidget);
      expect(find.byKey(const Key('material-detail-edit')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
