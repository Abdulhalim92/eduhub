/// Плоский список схем выплат для экрана «Схема выплат» (только просмотр).
/// Схема группы важнее схемы филиала, схема филиала важнее схемы курса
/// (CTR-PAY-010): записи идут от узкого правила к широкому.
library;

import 'salary_calc.dart';

enum SchemeScope { group, branch, course }

class SchemeEntry {
  const SchemeEntry({
    required this.scope,
    required this.name,
    required this.course,
    required this.terms,
  });

  final SchemeScope scope;

  /// Название группы, филиала или курса, к которому относится схема.
  final String name;
  final String course;
  final RateTerms terms;
}

/// Записи по договорённостям [cards]; [groupNames] — названия групп по id.
/// Группа без известного названия показывается как «#id».
List<SchemeEntry> buildSchemeEntries(
  List<RateCard> cards,
  Map<int, String> groupNames,
) {
  final out = <SchemeEntry>[];
  for (final c in cards) {
    for (final e in c.groupOverrides.entries) {
      out.add(SchemeEntry(
        scope: SchemeScope.group,
        name: groupNames[e.key] ?? '#${e.key}',
        course: c.course,
        terms: e.value,
      ));
    }
    for (final e in c.branchOverrides.entries) {
      out.add(SchemeEntry(
        scope: SchemeScope.branch,
        name: e.key,
        course: c.course,
        terms: e.value,
      ));
    }
    out.add(SchemeEntry(
      scope: SchemeScope.course,
      name: c.course,
      course: c.course,
      terms: c.terms,
    ));
  }
  return out;
}
