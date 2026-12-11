import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/design/paginated_list.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';

void main() {
  group('PaginatedSection (виджет)', () {
    Widget host(Widget child, {double width = 390}) => MaterialApp(
          builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: SingleChildScrollView(child: child),
              ),
            ),
          ),
        );

    Widget section(List<int> items, {Object? resetKey}) => PaginatedSection<int>(
          key: const ValueKey('section'),
          items: items,
          resetKey: resetKey,
          separatorBuilder: (_, __) => const Divider(),
          itemBuilder: (_, item, globalIndex) => Text(
            'item-$item-$globalIndex',
            key: Key('item-$item'),
          ),
        );

    testWidgets('режет набор по 10 и показывает первую страницу',
        (tester) async {
      await tester.pumpWidget(host(section(List.generate(25, (i) => i))));

      expect(find.byKey(const Key('item-0')), findsOneWidget);
      expect(find.byKey(const Key('item-9')), findsOneWidget);
      expect(find.byKey(const Key('item-10')), findsNothing);
      expect(find.text('1–10 из 25'), findsOneWidget);
      // 10 элементов → 9 разделителей между ними.
      expect(find.byType(Divider), findsNWidgets(9));
    });

    testWidgets('«вперёд» показывает следующую страницу и глобальный индекс',
        (tester) async {
      await tester.pumpWidget(host(section(List.generate(25, (i) => i))));

      await tester.tap(find.byKey(const Key('paginatorNext')));
      await tester.pump();

      expect(find.byKey(const Key('item-9')), findsNothing);
      expect(find.byKey(const Key('item-10')), findsOneWidget);
      expect(find.byKey(const Key('item-19')), findsOneWidget);
      // Глобальный индекс сохраняется (не обнуляется на странице).
      expect(find.text('item-10-10'), findsOneWidget);
      expect(find.text('1–10 из 25'), findsNothing);
      expect(find.text('11–20 из 25'), findsOneWidget);
    });

    testWidgets('последняя страница содержит остаток', (tester) async {
      await tester.pumpWidget(host(section(List.generate(25, (i) => i))));

      await tester.tap(find.byKey(const Key('page-3')));
      await tester.pump();

      expect(find.byKey(const Key('item-20')), findsOneWidget);
      expect(find.byKey(const Key('item-24')), findsOneWidget);
      expect(find.text('21–25 из 25'), findsOneWidget);
    });

    testWidgets('смена resetKey возвращает на первую страницу',
        (tester) async {
      final items = List.generate(25, (i) => i);
      await tester.pumpWidget(host(section(items, resetKey: 'a')));
      await tester.tap(find.byKey(const Key('page-3')));
      await tester.pump();
      expect(find.byKey(const Key('item-20')), findsOneWidget);

      // Тот же State (одинаковый ключ), но новый resetKey → страница 1.
      await tester.pumpWidget(host(section(items, resetKey: 'b')));
      await tester.pump();
      expect(find.byKey(const Key('item-0')), findsOneWidget);
      expect(find.byKey(const Key('item-20')), findsNothing);
    });

    testWidgets('уменьшение набора зажимает номер страницы в границы',
        (tester) async {
      await tester.pumpWidget(host(section(List.generate(25, (i) => i))));
      await tester.tap(find.byKey(const Key('page-3')));
      await tester.pump();

      // Набор сократился до 5 — без исключений, показаны все 5.
      await tester.pumpWidget(host(section(List.generate(5, (i) => i))));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('item-0')), findsOneWidget);
      expect(find.byKey(const Key('item-4')), findsOneWidget);
      expect(find.text('1–5 из 5'), findsOneWidget);
    });

    testWidgets('набор ≤ 10: номера страниц скрыты', (tester) async {
      await tester.pumpWidget(host(section(List.generate(7, (i) => i))));
      expect(find.text('1–7 из 7'), findsOneWidget);
      expect(find.byKey(const Key('paginatorNext')), findsNothing);
    });
  });
}
