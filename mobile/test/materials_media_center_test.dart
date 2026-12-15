import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/materials/content_logic.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/material_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/materials_screen.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

Topic topic(List<ContentItem> items) => Topic(
      id: 1,
      groupId: 10,
      groupName: 'G',
      courseName: 'C',
      title: 'T',
      items: items,
    );

ContentItem item(int id, ContentKind k, {MaterialFormat? f}) => ContentItem(
      id: id,
      topicId: 1,
      kind: k,
      title: 'item$id',
      status: PublishStatus.published,
      format: f,
    );

void main() {
  group('фильтр «Текстовые / Видео»', () {
    final topics = [
      topic([
        item(1, ContentKind.material, f: MaterialFormat.video),
        item(2, ContentKind.material, f: MaterialFormat.pdf),
        item(3, ContentKind.material, f: MaterialFormat.note),
        item(4, ContentKind.material), // без формата
        item(5, ContentKind.assignment),
        item(6, ContentKind.quiz),
      ]),
    ];
    List<int> ids(ContentQuery q) =>
        queryContent(topics, q, pageSize: 50).entries.map((e) => e.item.id).toList()
          ..sort();

    test('видео — только видео-материалы', () {
      expect(ids(const ContentQuery(media: MaterialMedia.video)), [1]);
    });

    test('текстовые — материалы не-видео, включая без формата; ДЗ и тесты не попадают', () {
      expect(ids(const ContentQuery(media: MaterialMedia.text)), [2, 3, 4]);
    });

    test('без подвида — всё', () {
      expect(ids(const ContentQuery()), [1, 2, 3, 4, 5, 6]);
    });

    test('подвид сбрасывается при смене раздела и входит в «есть фильтры»', () {
      const q = ContentQuery(kind: ContentKind.material, media: MaterialMedia.video);
      expect(q.hasFilters, isTrue);
      expect(q.copyWith(kind: ContentKind.quiz).media, isNull);
      expect(q.copyWith(clearKind: true).media, isNull);
      expect(q.copyWith(status: PublishStatus.draft).media, MaterialMedia.video);
      expect(q.key, isNot(const ContentQuery(kind: ContentKind.material).key));
    });
  });

  group('экран «Материалы»', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
    });

    Future<AppState> teacherState() async {
      final state = AppState();
      await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
      await state.selectMembership(const Membership(
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'teacher',
        branchId: 11,
      ));
      return state;
    }

    testWidgets('форматы видны в «Фильтрах», фильтруют список и сбрасываются при переключении в «Тесты»',
        (tester) async {
      tester.view.physicalSize = const Size(900, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.folder_copy_outlined).last);
      await tester.pumpAndSettle();

      expect(find.byType(MaterialsScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('media-video')), findsNothing,
          reason: 'формат материала скрыт в шторке «Фильтры»');

      await tester.tap(find.byKey(const Key('materials-filters-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('media-video')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('media-video')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('filters-show')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Видео: '), findsWidgets);
      expect(find.textContaining('Учебник: '), findsNothing);
      expect(find.textContaining('Презентация: '), findsNothing);

      await tester.tap(find.byKey(const ValueKey('section-quiz')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('materials-filters-count')), findsNothing,
          reason: 'в «Тестах» фильтр формата материала сброшен');
    });

    testWidgets('центр меняется из каталога «Материалов», вкладка остаётся',
        (tester) async {
      tester.view.physicalSize = const Size(900, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = await teacherState();
      final other = state.centersForRole('teacher').firstWhere((c) => c.tenantId != 1);
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.folder_copy_outlined).last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('materials-tab-catalog')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('catalog-change-center')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(other.tenantName).last);
      await tester.pumpAndSettle();

      expect(state.session!.tenantId, other.tenantId);
      expect(find.byType(MaterialsScreen), findsOneWidget,
          reason: 'после смены центра открыта та же вкладка «Материалы»');
    });
  });
}
