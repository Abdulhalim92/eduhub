import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import 'materials_form_screen.dart';

/// Экран «Фильтры» вкладки «Занятия» (эскиз `Filters`): тип, формат, статус,
/// группа, название и группировка. Изменения накапливаются локально и
/// применяются кнопкой «Показать»; «Сбросить» очищает всё, кроме выбранной
/// группы. Закрывается новым [ContentQuery] или `null` (без изменений).
///
/// ДЗ и тесты всегда относятся к группе: если выбран такой тип, а группа не
/// выбрана, подставляется [fallbackGroupId] (последняя выбранная или первая).
class MaterialsFiltersScreen extends StatefulWidget {
  const MaterialsFiltersScreen({
    super.key,
    required this.query,
    required this.groups,
    this.fallbackGroupId,
  });

  final ContentQuery query;
  final List<TeacherGroup> groups;
  final int? fallbackGroupId;

  @override
  State<MaterialsFiltersScreen> createState() => _MaterialsFiltersScreenState();
}

class _MaterialsFiltersScreenState extends State<MaterialsFiltersScreen> {
  late ContentView _view = widget.query.view;
  late ContentKind? _kind = widget.query.kind;
  late MaterialMedia? _media = widget.query.media;
  late PublishStatus? _status = widget.query.status;
  late int? _groupId = widget.query.groupId;
  late final TextEditingController _title =
      TextEditingController(text: widget.query.search);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _reset() => setState(() {
        _view = ContentView.byGroup;
        _kind = null;
        _media = null;
        _status = null;
        _title.clear();
      });

  void _setType(ContentKind? kind, {MaterialMedia? media}) => setState(() {
        _kind = kind;
        _media = kind == ContentKind.material ? media : null;
      });

  void _show() {
    var group = _groupId;
    final needsGroup =
        _kind == ContentKind.assignment || _kind == ContentKind.quiz;
    if (needsGroup && group == null) {
      final fb = widget.fallbackGroupId;
      group = (fb != null && widget.groups.any((g) => g.id == fb))
          ? fb
          : widget.groups.firstOrNull?.id;
    }
    Navigator.of(context).pop(ContentQuery(
      view: _view,
      search: _title.text.trim(),
      kind: _kind,
      status: _status,
      groupId: group,
      media: _kind == ContentKind.material ? _media : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final video = _media == MaterialMedia.video;
    return MaterialsFormScreen(
      title: s.matFiltersTitle,
      subtitle: s.matFiltersSubtitle,
      actions: [
        LiniyaButton.secondary(
          key: const Key('filters-reset'),
          label: s.matFiltersReset,
          onPressed: _reset,
        ),
        LiniyaButton(
          key: const Key('filters-show'),
          label: s.matFiltersShow,
          onPressed: _show,
        ),
      ],
      children: [
        MaterialsFieldLabel(s.matFilterType),
        Wrap(spacing: 8, runSpacing: 8, children: [
          LiniyaPillChip(
            key: const ValueKey('type-material'),
            label: s.kindLabel(ContentKind.material),
            icon: Icons.folder_copy_outlined,
            selected: _kind == ContentKind.material && !video,
            onTap: () => _setType(ContentKind.material),
          ),
          LiniyaPillChip(
            key: const ValueKey('type-assignment'),
            label: s.kindLabel(ContentKind.assignment),
            icon: Icons.assignment_outlined,
            selected: _kind == ContentKind.assignment,
            onTap: () => _setType(ContentKind.assignment),
          ),
          LiniyaPillChip(
            key: const ValueKey('type-quiz'),
            label: s.kindLabel(ContentKind.quiz),
            icon: Icons.quiz_outlined,
            selected: _kind == ContentKind.quiz,
            onTap: () => _setType(ContentKind.quiz),
          ),
          LiniyaPillChip(
            key: const ValueKey('type-video'),
            label: s.matKindVideo,
            icon: Icons.play_circle_outline,
            selected: video,
            onTap: () =>
                _setType(ContentKind.material, media: MaterialMedia.video),
          ),
        ]),
        const SizedBox(height: 16),
        MaterialsFieldLabel(s.matFormatLabel),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in <MaterialMedia?>[
            null,
            MaterialMedia.text,
            MaterialMedia.video,
          ])
            LiniyaPillChip(
              key: ValueKey('media-${m?.name ?? 'all'}'),
              label: switch (m) {
                null => s.mediaAll,
                MaterialMedia.text => s.mediaText,
                MaterialMedia.video => s.mediaVideo,
              },
              selected: _media == m,
              onTap: () => setState(() {
                _media = m;
                if (m != null) _kind = ContentKind.material;
              }),
            ),
        ]),
        const SizedBox(height: 16),
        MaterialsFieldLabel(s.statusFilterLabel),
        Wrap(spacing: 8, runSpacing: 8, children: [
          LiniyaPillChip(
            key: const ValueKey('status-all'),
            label: s.all,
            selected: _status == null,
            onTap: () => setState(() => _status = null),
          ),
          for (final st in PublishStatus.values)
            LiniyaPillChip(
              key: ValueKey('status-${st.name}'),
              label: s.publishStatusLabel(st.name),
              selected: _status == st,
              onTap: () => setState(() => _status = st),
            ),
        ]),
        const SizedBox(height: 16),
        MaterialsFieldLabel(s.matFilterGroup),
        Wrap(spacing: 8, runSpacing: 8, children: [
          LiniyaPillChip(
            key: const ValueKey('filter-group-all'),
            label: s.matAllGroups,
            selected: _groupId == null,
            onTap: () => setState(() => _groupId = null),
          ),
          for (final g in widget.groups)
            LiniyaPillChip(
              key: ValueKey('filter-group-${g.id}'),
              label: g.name,
              selected: _groupId == g.id,
              onTap: () => setState(() => _groupId = g.id),
            ),
        ]),
        const SizedBox(height: 16),
        MaterialsFieldLabel(s.matFilterName),
        TextField(
          key: const Key('filter-title'),
          controller: _title,
          decoration: InputDecoration(hintText: s.matFilterNameHint),
        ),
        const SizedBox(height: 16),
        MaterialsFieldLabel(s.matGrouping),
        Wrap(spacing: 8, runSpacing: 8, children: [
          LiniyaPillChip(
            key: const Key('view-byGroup'),
            label: s.matGroupByCourse,
            selected: _view == ContentView.byGroup,
            onTap: () => setState(() => _view = ContentView.byGroup),
          ),
          LiniyaPillChip(
            key: const Key('view-byLesson'),
            label: s.matGroupByDate,
            selected: _view == ContentView.byLesson,
            onTap: () => setState(() => _view = ContentView.byLesson),
          ),
          LiniyaPillChip(
            key: const Key('view-all'),
            label: s.matGroupFlat,
            selected: _view == ContentView.all,
            onTap: () => setState(() => _view = ContentView.all),
          ),
        ]),
      ],
    );
  }
}
