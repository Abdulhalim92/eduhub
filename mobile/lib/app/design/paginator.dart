import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../theme.dart';

/// Размер страницы по `docs/design/ui-principles.md`.
const int kPageSize = 10;

/// Число страниц: `ceil(total / pageSize)`; 0 для пустого набора.
int pageCount(int total, int pageSize) =>
    total <= 0 || pageSize <= 0 ? 0 : (total + pageSize - 1) ~/ pageSize;

/// Номер страницы в границах `1..pages` (для пустого набора — 1).
int clampPage(int page, int pages) => pages < 1 ? 1 : page.clamp(1, pages);

/// Границы показанных записей (1-based, включительно): «1–10 из 87».
({int from, int to}) pageSpan(int page, int total, int pageSize) {
  if (total <= 0) return (from: 0, to: 0);
  final from = (page - 1) * pageSize + 1;
  return (from: from, to: math.min(total, page * pageSize));
}

/// Окно номеров страниц: `null` — многоточие. Первая и последняя страницы всегда
/// видны, всего не больше [slots] элементов, например `1 … 4 5 6 … 12`.
List<int?> pageWindow(int current, int totalPages, {int slots = 7}) {
  if (totalPages < 1) return const [];
  final s = math.max(5, slots);
  if (totalPages <= s) return [for (var i = 1; i <= totalPages; i++) i];
  final c = clampPage(current, totalPages);
  if (c <= s - 3) {
    return [for (var i = 1; i <= s - 2; i++) i, null, totalPages];
  }
  if (c >= totalPages - (s - 4)) {
    return [
      1,
      null,
      for (var i = totalPages - (s - 3); i <= totalPages; i++) i
    ];
  }
  final middle = s - 4;
  final start = c - (middle - 1) ~/ 2;
  return [
    1,
    null,
    for (var i = start; i < start + middle; i++) i,
    null,
    totalPages
  ];
}

/// Постраничная навигация: подпись «1–10 из 87», «назад / вперёд», номера страниц.
///
/// * на узком экране (< 7 кнопок по 48 dp) окно номеров сворачивается до «3 / 12»;
/// * один экземпляр на список; загрузкой и ошибкой управляет экран через
///   [loading], [failed] и [onRetry]: предыдущая страница остаётся на месте;
/// * при [totalPages] <= 1 остаётся только подпись.
class Paginator extends StatelessWidget {
  const Paginator({
    super.key,
    required this.page,
    required this.total,
    required this.pageSize,
    required this.onPageChanged,
    this.loading = false,
    this.failed = false,
    this.onRetry,
  });

  final int page;
  final int total;
  final int pageSize;
  final ValueChanged<int> onPageChanged;
  final bool loading;
  final bool failed;
  final VoidCallback? onRetry;

  static const double _cell = 48;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final subtle = dark ? LiniyaColors.darkSubtext : LiniyaColors.slate500;
    final pages = pageCount(total, pageSize);
    if (total <= 0) return const SizedBox.shrink();
    final current = clampPage(page, pages);
    final span = pageSpan(current, total, pageSize);

    final caption = Text(
      s.pageRange(span.from, span.to, total),
      key: const Key('paginatorCaption'),
      style: TextStyle(
        fontSize: 12,
        color: subtle,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          caption,
          if (failed) ...[
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(s.pageLoadFailed,
                    style: const TextStyle(
                        fontSize: 12, color: LiniyaColors.red700)),
                TextButton(
                  key: const Key('paginatorRetry'),
                  onPressed: onRetry,
                  child: Text(s.retry),
                ),
              ],
            ),
          ],
          if (pages > 1)
            LayoutBuilder(builder: (context, c) {
              final fit = ((c.maxWidth - 2 * _cell) / _cell).floor();
              final compact = fit < 5;
              final slots = math.min(7, fit.isOdd ? fit : fit - 1);
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _arrow(context, s,
                      forward: false, current: current, pages: pages),
                  if (compact)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: _cell * 1.5),
                      child: Semantics(
                        label: s.pageOf(current, pages),
                        child: ExcludeSemantics(
                          child: Text(
                            '$current / $pages',
                            key: const Key('paginatorCompact'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    for (final p in pageWindow(current, pages, slots: slots))
                      p == null
                          ? SizedBox(
                              width: _cell * 0.6,
                              height: _cell,
                              child: Center(
                                  child: Text('…',
                                      style: TextStyle(color: subtle))))
                          : _number(context, s, p, p == current),
                  _arrow(context, s,
                      forward: true, current: current, pages: pages),
                ],
              );
            }),
        ],
      ),
    );
  }

  Widget _arrow(BuildContext context, AppStrings s,
      {required bool forward, required int current, required int pages}) {
    final target = forward ? current + 1 : current - 1;
    final enabled = target >= 1 && target <= pages;
    return Semantics(
      button: true,
      enabled: enabled,
      label: forward ? s.pageNext : s.pagePrev,
      excludeSemantics: true,
      onTap: enabled ? () => onPageChanged(target) : null,
      child: SizedBox(
        width: _cell,
        height: _cell,
        child: InkResponse(
          key: Key(forward ? 'paginatorNext' : 'paginatorPrev'),
          onTap: enabled ? () => onPageChanged(target) : null,
          radius: 24,
          child: Icon(
            forward ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
            size: 28,
            color: enabled
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).disabledColor,
          ),
        ),
      ),
    );
  }

  Widget _number(BuildContext context, AppStrings s, int p, bool selected) {
    final cs = Theme.of(context).colorScheme;
    // Пока грузится другая страница, на текущую можно вернуться (отмена запроса).
    final tappable = !selected || loading;
    return Semantics(
      button: true,
      selected: selected,
      label: s.pageNumber(p),
      excludeSemantics: true,
      onTap: tappable ? () => onPageChanged(p) : null,
      child: SizedBox(
        width: _cell,
        height: _cell,
        child: InkResponse(
          key: Key('page-$p'),
          onTap: tappable ? () => onPageChanged(p) : null,
          radius: 24,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? cs.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(LiniyaRadii.field - 2),
              ),
              child: Text(
                '$p',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? cs.onPrimary : cs.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Тонкая полоска загрузки над списком (предыдущая страница остаётся видна).
class PageLoadingBar extends StatelessWidget {
  const PageLoadingBar({super.key, required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 2,
        child: active
            ? const LinearProgressIndicator(
                key: Key('pageLoadingBar'),
                minHeight: 2,
                borderRadius: BorderRadius.zero)
            : null,
      );
}
