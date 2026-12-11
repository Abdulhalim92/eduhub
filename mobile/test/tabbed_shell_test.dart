import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/tabbed_shell.dart';

/// Простой экран: заголовок и кнопки «открыть внутри вкладки» / «на весь экран».
class _Page extends StatelessWidget {
  const _Page(this.title, {this.depth = 0});
  final String title;
  final int depth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: depth == 0 ? null : AppBar(title: Text('$title $depth')),
      body: Column(children: [
        Text('page:$title:$depth'),
        TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => _Page(title, depth: depth + 1))),
          child: Text('inner-$title-$depth'),
        ),
        TextButton(
          onPressed: () => pushFullScreen<void>(
              context,
              (_) => const Scaffold(body: Text('fullscreen'))),
          child: Text('full-$title-$depth'),
        ),
      ]),
    );
  }
}

Widget _app({VoidCallback? onExit}) => MaterialApp(
      home: TabbedShell(
        onExit: onExit,
        rootAppBarBuilder: (_, i) => AppBar(title: Text('root-bar-$i')),
        tabs: [
          for (final t in ['A', 'B', 'C'])
            TabbedShellTab(
              destination: NavigationDestination(
                  icon: const Icon(Icons.circle), label: 'tab$t'),
              rootBuilder: (_) => _Page(t),
            ),
        ],
      ),
    );

void main() {
  Future<void> narrow(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('нижнее меню видно на внутреннем экране, верхняя панель корня скрыта',
      (tester) async {
    await narrow(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('root-bar-0'), findsOneWidget);

    await tester.tap(find.text('inner-A-0'));
    await tester.pumpAndSettle();
    expect(find.text('page:A:1'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('root-bar-0'), findsNothing,
        reason: 'у внутреннего экрана свой AppBar');
  });

  testWidgets('история вкладки сохраняется при переключении', (tester) async {
    await narrow(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('inner-A-0'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('inner-A-1'));
    await tester.pumpAndSettle();
    expect(find.text('page:A:2'), findsOneWidget);

    await tester.tap(find.text('tabB'));
    await tester.pumpAndSettle();
    expect(find.text('page:B:0'), findsOneWidget);
    expect(find.text('root-bar-1'), findsOneWidget);

    await tester.tap(find.text('tabA'));
    await tester.pumpAndSettle();
    expect(find.text('page:A:2'), findsOneWidget,
        reason: 'вкладка A осталась на глубине 2');
  });

  testWidgets('нажатие на активную вкладку возвращает на корень',
      (tester) async {
    await narrow(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('inner-A-0'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('inner-A-1'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('tabA'));
    await tester.pumpAndSettle();
    expect(find.text('page:A:0'), findsOneWidget);
    expect(find.text('page:A:1'), findsNothing);
    expect(find.text('root-bar-0'), findsOneWidget);
  });

  testWidgets('«Назад»: внутренний экран, затем первая вкладка, затем выход',
      (tester) async {
    await narrow(tester);
    var exits = 0;
    await tester.pumpWidget(_app(onExit: () => exits++));
    await tester.pumpAndSettle();

    await tester.tap(find.text('tabB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('inner-B-0'));
    await tester.pumpAndSettle();
    expect(find.text('page:B:1'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('page:B:0'), findsOneWidget, reason: 'сначала внутри вкладки');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('page:A:0'), findsOneWidget, reason: 'затем первая вкладка');
    expect(exits, 0);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(exits, 1, reason: 'и только потом выход');
  });

  testWidgets('полноэкранный поток скрывает меню, «Назад» возвращает в оболочку',
      (tester) async {
    await narrow(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('inner-A-0'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('full-A-1'));
    await tester.pumpAndSettle();
    expect(find.text('fullscreen'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('fullscreen'), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('page:A:1'), findsOneWidget,
        reason: 'история вкладки не потеряна');
  });

  testWidgets('диалоги и снекбары работают внутри вкладки', (tester) async {
    await narrow(tester);
    await tester.pumpWidget(MaterialApp(
      home: TabbedShell(
        rootAppBarBuilder: (_, __) => AppBar(),
        tabs: [
          TabbedShellTab(
            destination: const NavigationDestination(
                icon: Icon(Icons.circle), label: 'x'),
            rootBuilder: (c) => Scaffold(
              body: Builder(
                builder: (c) => Column(children: [
                  TextButton(
                    onPressed: () => showDialog<void>(
                        context: c,
                        builder: (_) => const AlertDialog(title: Text('dlg'))),
                    child: const Text('open-dialog'),
                  ),
                  TextButton(
                    onPressed: () => ScaffoldMessenger.of(c)
                        .showSnackBar(const SnackBar(content: Text('snack'))),
                    child: const Text('open-snack'),
                  ),
                ]),
              ),
            ),
          ),
          TabbedShellTab(
            destination: const NavigationDestination(
                icon: Icon(Icons.circle), label: 'y'),
            rootBuilder: (_) => const SizedBox(),
          ),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open-dialog'));
    await tester.pumpAndSettle();
    expect(find.text('dlg'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open-snack'));
    await tester.pump();
    expect(find.text('snack'), findsOneWidget);
  });

  testWidgets('контроллер переключает активную вкладку изнутри',
      (tester) async {
    await narrow(tester);
    final controller = TabbedShellController();
    await tester.pumpWidget(MaterialApp(
      home: TabbedShell(
        controller: controller,
        rootAppBarBuilder: (_, i) => AppBar(title: Text('root-bar-$i')),
        tabs: [
          for (final t in ['A', 'B', 'C'])
            TabbedShellTab(
              destination: NavigationDestination(
                  icon: const Icon(Icons.circle), label: 'tab$t'),
              rootBuilder: (_) => _Page(t),
            ),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('page:A:0'), findsOneWidget);

    controller.goTo(2);
    await tester.pumpAndSettle();
    expect(find.text('root-bar-2'), findsOneWidget);
    expect(find.text('page:C:0'), findsOneWidget);
  });
}
