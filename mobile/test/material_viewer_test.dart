import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/data/models/material_content_models.dart';
import 'package:liniya_mobile/data/models/material_models.dart';
import 'package:liniya_mobile/features/teacher/material_viewers.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';

Widget _host(Widget child) => MaterialApp(
      builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

ContentItem _item(MaterialFormat format) => ContentItem(
      id: 1,
      topicId: 1,
      kind: ContentKind.material,
      title: 'Дроби',
      format: format,
      url: 'drobi.pdf',
    );

void main() {
  testWidgets('pdf: показывает текст содержимого и кнопку «Открыть как PDF»',
      (tester) async {
    await tester.pumpWidget(_host(MaterialViewer(
      item: _item(MaterialFormat.pdf),
      content: const MaterialContent(body: 'Дробь — часть целого.'),
    )));

    expect(find.byKey(const Key('file-note-view')), findsOneWidget);
    expect(find.byKey(const Key('open-content-pdf')), findsOneWidget);
    expect(find.textContaining('Дробь — часть целого'), findsOneWidget);
    // Старая карточка-заглушка больше не используется для pdf.
    expect(find.byKey(const Key('file-card')), findsNothing);
  });

  testWidgets('pdf без текста: пустое состояние, но кнопка PDF есть',
      (tester) async {
    await tester.pumpWidget(_host(MaterialViewer(
      item: _item(MaterialFormat.pdf),
      content: const MaterialContent(),
    )));

    expect(find.byKey(const Key('file-empty')), findsOneWidget);
    expect(find.byKey(const Key('open-content-pdf')), findsOneWidget);
  });

  testWidgets('note: текстовый конспект рендерится как есть', (tester) async {
    await tester.pumpWidget(_host(MaterialViewer(
      item: _item(MaterialFormat.note),
      content: const MaterialContent(body: '# Заголовок\nтекст'),
    )));
    expect(find.byKey(const Key('note-view')), findsOneWidget);
  });
}
