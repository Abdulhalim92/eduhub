import 'package:flutter/material.dart';

import '../../core/salary/income_filter.dart';
import '../../data/models/auth_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_income_strings.dart';
import '../../state/income_loader.dart';
import 'income_choice_sheet.dart';

bool sameCenterSet(Set<int> a, Set<int> b) =>
    a.length == b.length && a.containsAll(b);

/// Выбор центров: «Все центры» или один центр. Возвращает набор id; `null` —
/// лист закрыт без выбора.
Future<Set<int>?> pickIncomeCenters(
  BuildContext context, {
  required List<Membership> centers,
  required Set<int> selected,
}) async {
  final s = L10n.of(context);
  final all = {for (final m in centers) m.tenantId};
  final picked = await showIncomeChoiceSheet<Set<int>>(
    context,
    title: s.incomeFilterCenterTitle,
    selected: selected,
    equals: sameCenterSet,
    options: [
      IncomeChoiceOption(all, s.allCentersLabel,
          key: 'incomeOption-center-all'),
      for (final m in centers)
        IncomeChoiceOption({m.tenantId}, m.tenantName,
            key: 'incomeOption-center-${m.tenantId}'),
    ],
  );
  return picked?.value;
}

/// Выбор группы среди [groups]. Результат в обёртке: значение `null` означает
/// «Все группы», сам `null` — лист закрыт без выбора.
Future<IncomeChoicePicked<int?>?> pickIncomeGroup(
  BuildContext context, {
  required List<IncomeGroupOption> groups,
  required Map<int, String> centerNames,
  required bool showCenter,
  required int? selected,
}) {
  final s = L10n.of(context);
  return showIncomeChoiceSheet<int?>(
    context,
    title: s.incomeFilterGroupTitle,
    selected: selected,
    equals: (a, b) => a == b,
    emptyHint: groups.isEmpty ? s.incomeGroupsUnavailable : null,
    options: [
      IncomeChoiceOption<int?>(null, s.allGroupsLabel,
          key: 'incomeOption-group-all'),
      for (final g in groups)
        IncomeChoiceOption<int?>(g.id, g.name,
            sub: showCenter ? centerNames[g.centerId] : null,
            key: 'incomeOption-group-${g.id}'),
    ],
  );
}

/// Выбор схемы; обёртка как у [pickIncomeGroup] (`null` значения — «Все схемы»).
Future<IncomeChoicePicked<IncomeScheme?>?> pickIncomeScheme(
  BuildContext context, {
  required IncomeScheme? selected,
}) {
  final s = L10n.of(context);
  return showIncomeChoiceSheet<IncomeScheme?>(
    context,
    title: s.incomeFilterSchemeTitle,
    selected: selected,
    equals: (a, b) => a == b,
    options: [
      IncomeChoiceOption<IncomeScheme?>(null, s.allSchemesLabel,
          key: 'incomeOption-scheme-all'),
      for (final k in kIncomeFilterSchemes)
        IncomeChoiceOption<IncomeScheme?>(k, s.incomeSchemeFilterName(k),
            key: 'incomeOption-scheme-${k.name}'),
    ],
  );
}
