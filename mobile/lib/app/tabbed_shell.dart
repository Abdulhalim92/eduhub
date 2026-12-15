import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'design/motion.dart';
import 'widgets.dart';

/// Вкладка [TabbedShell]: пункт нижнего меню и корневой экран вкладки.
class TabbedShellTab {
  const TabbedShellTab({required this.destination, required this.rootBuilder});

  final NavigationDestination destination;

  /// Корневой экран вкладки. Все `Navigator.of(context).push(...)` внутри него
  /// попадают во внутренний Navigator вкладки, поэтому нижнее меню остаётся.
  final WidgetBuilder rootBuilder;
}

/// Открывает экран поверх всей оболочки (нижнее меню скрыто): прохождение
/// теста, редакторы, камера/QR и любые экраны с несохранённым вводом.
///
/// Использует корневой Navigator приложения, а не навигатор вкладки.
Future<T?> pushFullScreen<T>(BuildContext context, WidgetBuilder builder) {
  return Navigator.of(context, rootNavigator: true)
      .push<T>(MaterialPageRoute<T>(builder: builder));
}

/// Открывает экран внутри навигатора текущей вкладки: нижнее меню остаётся
/// видно. Так открываются все экраны кабинета преподавателя; без [TabbedShell]
/// выше по дереву поведение совпадает с обычным `Navigator.push`.
Future<T?> pushInTab<T>(BuildContext context, WidgetBuilder builder) {
  return Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: builder));
}

/// Даёт экранам вкладки доступ к переключению вкладок без явной передачи
/// контроллера (например, «Написать родителю» на итоговом экране урока).
class TabbedShellScope extends InheritedWidget {
  const TabbedShellScope({
    super.key,
    required this.goTo,
    required this.controller,
    required super.child,
  });

  /// Переключить активную вкладку.
  final void Function(int index) goTo;

  /// Контроллер оболочки. Переживает пересборку оболочки (смену центра), если
  /// его передали в [TabbedShell.controller]: экран, который сам меняет центр,
  /// берёт его заранее и после смены открывает следующий экран во вкладке
  /// новой оболочки.
  final TabbedShellController controller;

  static TabbedShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabbedShellScope>();

  @override
  bool updateShouldNotify(TabbedShellScope old) => false;
}

/// Императивное переключение вкладок [TabbedShell] изнутри вкладки
/// (например, кнопка «К оплатам» на экране ребёнка у родителя).
class TabbedShellController {
  _TabbedShellState? _state;

  /// Переключает активную вкладку. До монтирования [TabbedShell] — no-op.
  void goTo(int index) => _state?._select(index);

  /// Активная вкладка или null, пока [TabbedShell] не смонтирован.
  int? get index => _state?._index;

  /// Открывает экран в навигаторе активной вкладки (меню остаётся видно).
  /// Возвращает null, если [TabbedShell] не смонтирован.
  Future<T?>? push<T>(WidgetBuilder builder) =>
      _state?._keys[_state!._index].currentState
          ?.push<T>(MaterialPageRoute<T>(builder: builder));
}

/// Нижнее меню с отдельным вложенным Navigator у каждой вкладки.
///
/// * меню видно на всех внутренних экранах вкладки;
/// * у каждой вкладки своя история, она сохраняется при переключении;
/// * повторное нажатие на активную вкладку возвращает на её корень;
/// * системная «Назад»: внутренний экран вкладки -> первая вкладка -> выход;
/// * [rootAppBarBuilder] вызывается для вкладки; верхняя панель показывается
///   только на корневом экране вкладки (у внутренних экранов свой AppBar).
///
/// Подключение другой роли: заменить в её shell `AdaptiveScaffoldShell` +
/// `IndexedStack` на `TabbedShell(tabs: [...], rootAppBarBuilder: ...)`.
class TabbedShell extends StatefulWidget {
  const TabbedShell({
    super.key,
    required this.tabs,
    required this.rootAppBarBuilder,
    this.floatingActionButton,
    this.onExit,
    this.overlay,
    this.controller,
    this.initialIndex = 0,
    this.resetOnSelect = false,
  });

  final List<TabbedShellTab> tabs;

  /// Нажатие на пункт меню всегда открывает главную страницу вкладки: открытая
  /// ранее вложенная история вкладки сбрасывается. По умолчанию история
  /// сохраняется при переключении (как у остальных ролей).
  final bool resetOnSelect;
  final PreferredSizeWidget? Function(BuildContext context, int index)
      rootAppBarBuilder;
  final Widget? floatingActionButton;

  /// Необязательный контроллер для переключения вкладок изнутри.
  final TabbedShellController? controller;

  /// Вкладка при первом показе (например, сохранённая при пересборке после смены центра).
  final int initialIndex;

  /// Что делать на «Назад» с корня первой вкладки (по умолчанию закрыть приложение).
  final VoidCallback? onExit;

  /// Накладка поверх вкладок (например, ошибка первичной загрузки). Навигаторы
  /// вкладок остаются в дереве, поэтому их история не теряется.
  final Widget? overlay;

  @override
  State<TabbedShell> createState() => _TabbedShellState();
}

class _DepthObserver extends NavigatorObserver {
  _DepthObserver(this.onChanged);

  final void Function(int delta) onChanged;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged(1);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged(-1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged(-1);
}

class _TabbedShellState extends State<TabbedShell> {
  int _index = 0;
  late final List<GlobalKey<NavigatorState>> _keys;
  late final List<int> _depth;
  late final List<_DepthObserver> _observers;

  /// Собственный контроллер, если снаружи не передали.
  TabbedShellController? _ownController;

  TabbedShellController get _controller =>
      widget.controller ??
      (_ownController ??= TabbedShellController().._state = this);

  @override
  void initState() {
    super.initState();
    final n = widget.tabs.length;
    _keys =
        List.generate(n, (i) => GlobalKey<NavigatorState>(debugLabel: 'tab$i'));
    _index = widget.initialIndex.clamp(0, n - 1);
    _depth = List.filled(n, 0);
    _observers = List.generate(n, (i) => _DepthObserver((d) => _bump(i, d)));
    widget.controller?._state = this;
  }

  @override
  void didUpdateWidget(covariant TabbedShell old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, widget.controller)) {
      if (identical(old.controller?._state, this)) old.controller?._state = null;
      widget.controller?._state = this;
    }
  }

  @override
  void dispose() {
    if (identical(widget.controller?._state, this)) {
      widget.controller?._state = null;
    }
    super.dispose();
  }

  void _bump(int tab, int delta) {
    _depth[tab] += delta;
    if (!mounted) return;
    // Уведомление может прийти в фазе построения кадра: откладываем setState.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  bool get _atRoot => _depth[_index] <= 1;

  void _select(int i) {
    if (i == _index) {
      _keys[i].currentState?.popUntil((r) => r.isFirst);
      return;
    }
    // Режим «пункт меню = главная страница вкладки»: при переходе на другую
    // вкладку её вложенные экраны закрываются без анимации.
    if (widget.resetOnSelect) {
      _keys[i].currentState?.popUntil((r) => r.isFirst);
    }
    setState(() => _index = i);
  }

  Future<void> _onBack() async {
    final nav = _keys[_index].currentState;
    if (nav != null && nav.canPop()) {
      await nav.maybePop();
      return;
    }
    if (_index != 0) {
      setState(() => _index = 0);
      return;
    }
    (widget.onExit ?? SystemNavigator.pop)();
  }

  @override
  Widget build(BuildContext context) {
    // Выход разрешаем системе только с корня первой вкладки.
    final canExit = _index == 0 && _atRoot;
    return PopScope(
      canPop: canExit && widget.onExit == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _onBack();
      },
      child: TabbedShellScope(
        goTo: _select,
        controller: _controller,
        child: AdaptiveScaffoldShell(
          appBar: _atRoot ? widget.rootAppBarBuilder(context, _index) : null,
          body: Stack(
            children: [
              Positioned.fill(
                child: TabTransitionFrame(
                  tabIndex: _index,
                  child: IndexedStack(
                    index: _index,
                    children: [
                      for (var i = 0; i < widget.tabs.length; i++)
                        Navigator(
                          key: _keys[i],
                          observers: [_observers[i]],
                          onGenerateRoute: (_) => MaterialPageRoute<void>(
                            settings: const RouteSettings(name: '/'),
                            builder: widget.tabs[i].rootBuilder,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (widget.overlay != null)
                Positioned.fill(
                  child: Material(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: widget.overlay,
                  ),
                ),
            ],
          ),
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: [for (final t in widget.tabs) t.destination],
          floatingActionButton: widget.floatingActionButton,
        ),
      ),
    );
  }
}
