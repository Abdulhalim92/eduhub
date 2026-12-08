import 'package:flutter/material.dart';

import 'paginator.dart';

/// Секция списка с клиентской пагинацией по [kPageSize].
///
/// Держит номер страницы внутри, режет [items] по страницам и рендерит
/// элементы текущей страницы плюс [Paginator] снизу. Предназначена для
/// списков в памяти (mock-репозиторий): страница — это срез `skip/take`,
/// без запроса к сети.
///
/// * [itemBuilder] получает глобальный индекс элемента в [items] (не номер
///   внутри страницы), чтобы существующая логика по индексу не ломалась;
/// * [separatorBuilder] — разделитель между элементами страницы (индексы —
///   позиции внутри страницы: 0 между первым и вторым и т.д.);
/// * при смене [resetKey] (например, значения фильтра) страница сбрасывается
///   на первую; при уменьшении [items] номер страницы зажимается в границы;
/// * при `items.length <= pageSize` [Paginator] схлопывается до подписи
///   («1–N из N» он не показывает: см. `pages > 1` в [Paginator]).
class PaginatedSection<T> extends StatefulWidget {
  const PaginatedSection({
    super.key,
    required this.items,
    required this.itemBuilder,
    this.pageSize = kPageSize,
    this.separatorBuilder,
    this.resetKey,
  });

  final List<T> items;
  final Widget Function(BuildContext context, T item, int globalIndex)
      itemBuilder;
  final int pageSize;
  final IndexedWidgetBuilder? separatorBuilder;

  /// Когда меняется — пагинация возвращается на первую страницу.
  final Object? resetKey;

  @override
  State<PaginatedSection<T>> createState() => _PaginatedSectionState<T>();
}

class _PaginatedSectionState<T> extends State<PaginatedSection<T>> {
  int _page = 1;

  int get _pages => pageCount(widget.items.length, widget.pageSize);

  @override
  void didUpdateWidget(covariant PaginatedSection<T> old) {
    super.didUpdateWidget(old);
    final resetChanged = old.resetKey != widget.resetKey;
    final clamped = clampPage(_page, _pages);
    if (resetChanged) {
      _page = 1;
    } else if (clamped != _page) {
      _page = clamped;
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.items.length;
    final current = clampPage(_page, _pages);
    final start = (current - 1) * widget.pageSize;
    final end = (start + widget.pageSize).clamp(0, total);

    final children = <Widget>[];
    for (var i = start; i < end; i++) {
      if (widget.separatorBuilder != null && i > start) {
        children.add(widget.separatorBuilder!(context, i - start - 1));
      }
      children.add(widget.itemBuilder(context, widget.items[i], i));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...children,
        Paginator(
          page: current,
          total: total,
          pageSize: widget.pageSize,
          onPageChanged: (p) => setState(() => _page = p),
        ),
      ],
    );
  }
}
