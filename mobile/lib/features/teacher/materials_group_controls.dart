import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import 'materials_edu_style.dart';

const int _allGroupsValue = -1;

/// Количество включённых «дополнительных» фильтров (статус, формат, группировка):
/// число на кнопке фильтров.
int materialsExtraFilterCount(ContentQuery q) =>
    (q.status != null ? 1 : 0) +
    (q.media != null ? 1 : 0) +
    (q.view != ContentView.byGroup ? 1 : 0);

/// Панель вкладки «Занятия» в мятной шапке (эскиз `Materials`): выбор группы,
/// кнопки поиска и фильтров, раскрывающееся поле поиска, чипы типов
/// «Все / Материал / Задание / Тест / Видео» и сводка включённых фильтров.
class MaterialsGroupControls extends StatelessWidget {
  const MaterialsGroupControls({
    super.key,
    required this.groups,
    required this.query,
    required this.onQuery,
    required this.onGroup,
    required this.onKind,
    required this.searchController,
    required this.searchOpen,
    required this.onToggleSearch,
    required this.onSearchChanged,
    required this.onSearchClear,
    required this.onOpenFilters,
    required this.onResetAll,
  });

  final List<TeacherGroup> groups;
  final ContentQuery query;
  final ValueChanged<ContentQuery> onQuery;
  final ValueChanged<int?> onGroup;

  /// Выбор чипа типа; [media] задаётся только для «Видео».
  final void Function(ContentKind? kind, {MaterialMedia? media}) onKind;
  final TextEditingController searchController;
  final bool searchOpen;
  final VoidCallback onToggleSearch;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchClear;
  final VoidCallback onOpenFilters;
  final VoidCallback onResetAll;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final filterCount = materialsExtraFilterCount(query);
    final hasActive =
        filterCount > 0 || query.kind != null || query.search.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
                child: _GroupDropdown(
                    groups: groups, query: query, onGroup: onGroup)),
            const SizedBox(width: 8),
            _SquareButton(
              key: const Key('materials-search-toggle'),
              icon: Icons.search,
              tooltip: s.matSearchLabel,
              active: searchOpen,
              onTap: onToggleSearch,
            ),
            const SizedBox(width: 8),
            _SquareButton(
              key: const Key('materials-filters-btn'),
              icon: Icons.tune,
              tooltip: s.matFiltersLabel,
              active: filterCount > 0,
              badge: filterCount,
              onTap: onOpenFilters,
            ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: searchOpen
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _SearchField(
                    controller: searchController,
                    hint: s.contentSearchHint,
                    onChanged: onSearchChanged,
                    onClear: onSearchClear,
                  ),
                )
              : const SizedBox.shrink(),
        ),
        const SizedBox(height: 10),
        _KindChips(query: query, onKind: onKind),
        if (hasActive) ...[
          const SizedBox(height: 6),
          _ActiveFilters(
              query: query, onQuery: onQuery, onResetAll: onResetAll),
        ],
      ],
    );
  }
}

class _GroupDropdown extends StatelessWidget {
  const _GroupDropdown({
    required this.groups,
    required this.query,
    required this.onGroup,
  });

  final List<TeacherGroup> groups;
  final ContentQuery query;
  final ValueChanged<int?> onGroup;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final selected = query.groupId == null
        ? null
        : groups.where((g) => g.id == query.groupId).firstOrNull;
    final label = selected?.name ?? s.matAllGroups;

    PopupMenuItem<int> item(Key key, int value, String text, bool on) =>
        PopupMenuItem<int>(
          key: key,
          value: value,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    color: on ? cs.primary : cs.onSurface,
                  ),
                ),
              ),
              if (on) Icon(Icons.check, size: 18, color: cs.primary),
            ],
          ),
        );

    return PopupMenuButton<int>(
      key: const Key('materials-group-dropdown'),
      initialValue: query.groupId ?? _allGroupsValue,
      onSelected: (v) => onGroup(v == _allGroupsValue ? null : v),
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      itemBuilder: (ctx) => [
        item(const Key('group-opt-all'), _allGroupsValue, s.matAllGroups,
            query.groupId == null),
        for (final g in groups)
          item(ValueKey('group-opt-${g.id}'), g.id, g.name,
              query.groupId == g.id),
      ],
      child: Container(
        height: 46,
        padding: const EdgeInsets.fromLTRB(14, 0, 8, 0),
        decoration: BoxDecoration(
          color: EduStyle.controlFill(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: query.groupId != null
                ? cs.primary
                : EduStyle.controlBorder(context),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
            ),
            Icon(Icons.arrow_drop_down, size: 24, color: context.inkSubtle),
          ],
        ),
      ),
    );
  }
}

class _SquareButton extends StatelessWidget {
  const _SquareButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: active ? context.infoBg : EduStyle.controlFill(context),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color:
                        active ? cs.primary : EduStyle.controlBorder(context),
                    width: active ? 1.4 : 1,
                  ),
                ),
                child: Icon(icon,
                    size: 22, color: active ? cs.primary : cs.onSurface),
              ),
            ),
          ),
          if (badge > 0)
            Positioned(
              key: const Key('materials-filters-count'),
              top: -5,
              right: -5,
              child: IgnorePointer(
                child: Container(
                  constraints:
                      const BoxConstraints(minWidth: 17, minHeight: 17),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$badge',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: cs.onPrimary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: EduStyle.controlBorder(context)),
    );
    return SizedBox(
      height: 44,
      child: TextField(
        key: const Key('materials-search-field'),
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: EduStyle.controlFill(context),
          border: border,
          enabledBorder: border,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: cs.primary, width: 1.6),
          ),
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: controller.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onClear,
                )
              : null,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
      ),
    );
  }
}

class _KindChips extends StatelessWidget {
  const _KindChips({required this.query, required this.onKind});

  final ContentQuery query;
  final void Function(ContentKind? kind, {MaterialMedia? media}) onKind;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final video = query.media == MaterialMedia.video;
    final all = query.kind == null && query.media == null;
    return LiniyaPillChipRow(chips: [
      LiniyaPillChip(
        key: const ValueKey('section-all'),
        label: s.matKindAll,
        icon: Icons.apps_outlined,
        selected: all,
        onTap: () => onKind(null),
      ),
      LiniyaPillChip(
        key: const ValueKey('section-material'),
        label: s.kindLabel(ContentKind.material),
        icon: Icons.folder_copy_outlined,
        selected: query.kind == ContentKind.material && !video,
        onTap: () => onKind(ContentKind.material),
      ),
      LiniyaPillChip(
        key: const ValueKey('section-assignment'),
        label: s.kindLabel(ContentKind.assignment),
        icon: Icons.assignment_outlined,
        selected: query.kind == ContentKind.assignment,
        onTap: () => onKind(ContentKind.assignment),
      ),
      LiniyaPillChip(
        key: const ValueKey('section-quiz'),
        label: s.kindLabel(ContentKind.quiz),
        icon: Icons.quiz_outlined,
        selected: query.kind == ContentKind.quiz,
        onTap: () => onKind(ContentKind.quiz),
      ),
      LiniyaPillChip(
        key: const ValueKey('section-video'),
        label: s.matKindVideo,
        icon: Icons.play_circle_outline,
        selected: video,
        onTap: () => onKind(ContentKind.material, media: MaterialMedia.video),
      ),
    ]);
  }
}

class _ActiveFilters extends StatelessWidget {
  const _ActiveFilters({
    required this.query,
    required this.onQuery,
    required this.onResetAll,
  });

  final ContentQuery query;
  final ValueChanged<ContentQuery> onQuery;
  final VoidCallback onResetAll;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    Widget chip(String text, VoidCallback onDeleted) => InputChip(
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: context.infoBg,
          label: Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: context.infoFg,
            ),
          ),
          onDeleted: onDeleted,
        );
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (query.view != ContentView.byGroup)
            chip(
              query.view == ContentView.byLesson
                  ? s.matGroupByDate
                  : s.matGroupFlat,
              () => onQuery(query.copyWith(view: ContentView.byGroup)),
            ),
          if (query.media != null)
            chip(
              query.media == MaterialMedia.video ? s.mediaVideo : s.mediaText,
              () => onQuery(query.copyWith(clearMedia: true)),
            ),
          if (query.status != null)
            chip(
              s.publishStatusLabel(query.status!.name),
              () => onQuery(query.copyWith(clearStatus: true)),
            ),
          TextButton(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onResetAll,
            child: Text(s.resetFilters),
          ),
        ],
      ),
    );
  }
}
