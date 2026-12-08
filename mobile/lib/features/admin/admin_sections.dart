import 'package:flutter/material.dart';

import '../../app/design/paginated_list.dart';
import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart'; // форматирование сумм
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Обёртка загрузки данных раздела: состояния загрузка/ошибка/недоступно/пусто.
class _AsyncSection<T> extends StatefulWidget {
  const _AsyncSection({
    super.key,
    required this.title,
    required this.load,
    required this.builder,
    this.emptyText,
  });

  final String title;
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;
  final String? emptyText;

  @override
  State<_AsyncSection<T>> createState() => _AsyncSectionState<T>();
}

class _AsyncSectionState<T> extends State<_AsyncSection<T>> {
  T? _data;
  bool _loading = true;
  bool _notAvailable = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _notAvailable = false;
    });
    try {
      final d = await widget.load();
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (e is ApiException && e.isNotAvailable) {
          _notAvailable = true;
        } else {
          _error = e;
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: Builder(builder: (context) {
          if (_loading && _data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_notAvailable) {
            return _centeredHint(
                s.tr3('Раздел недоступен в режиме API.',
                    'Бахш дар ҳолати API дастрас нест.',
                    'Section is not available in API mode.'));
          }
          if (_error != null) {
            return ListView(children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  Text(formatUserError(_error!, s),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.dangerFg)),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _load, child: Text(s.retry)),
                ]),
              ),
            ]);
          }
          return widget.builder(context, _data as T);
        }),
      ),
    );
  }

  Widget _centeredHint(String text) => ListView(children: [
        Padding(
          padding: const EdgeInsets.all(28),
          child: Text(text, textAlign: TextAlign.center),
        ),
      ]);
}

Color _attColor(BuildContext context, String status) {
  switch (status) {
    case 'present':
      return context.successFg;
    case 'late':
      return context.warningFg;
    case 'excused':
      return context.infoFg;
    default:
      return context.dangerFg;
  }
}

/// Ученики центра + посещаемость (поиск, фильтр, пагинация).
class AdminStudentsScreen extends StatefulWidget {
  const AdminStudentsScreen({super.key, required this.appState});
  final AppState appState;

  @override
  State<AdminStudentsScreen> createState() => _AdminStudentsScreenState();
}

class _AdminStudentsScreenState extends State<AdminStudentsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return _AsyncSection<List<CenterStudentRow>>(
      title: s.tr3('Ученики центра', 'Донишҷӯёни марказ', 'Center students'),
      load: widget.appState.listCenterStudents,
      builder: (context, rows) {
        final q = _query.trim().toLowerCase();
        final filtered = q.isEmpty
            ? rows
            : rows
                .where((r) =>
                    r.name.toLowerCase().contains(q) ||
                    r.groupName.toLowerCase().contains(q))
                .toList();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: s.tr3('Поиск по имени или группе', 'Ҷустуҷӯ',
                    'Search by name or group'),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              s.tr3('Всего: ${filtered.length}', 'Ҳамагӣ: ${filtered.length}',
                  'Total: ${filtered.length}'),
              style: TextStyle(fontSize: 12, color: context.inkSubtle),
            ),
            const SizedBox(height: 6),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                    child: Text(s.tr3('Ничего не найдено', 'Чизе ёфт нашуд',
                        'Nothing found'))),
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: PaginatedSection<CenterStudentRow>(
                    items: filtered,
                    resetKey: q,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, r, _) => ListTile(
                      leading: CircleAvatar(
                        backgroundColor: context.infoBg,
                        child: Text(r.name.isNotEmpty ? r.name[0] : '?',
                            style: TextStyle(
                                color: context.infoFg,
                                fontWeight: FontWeight.w700)),
                      ),
                      title: Text(r.name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('${r.groupName} · ${r.branchName}',
                          style: const TextStyle(fontSize: 12)),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${r.attendancePct}%',
                              style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: _attColor(context, r.lastStatus))),
                          Text(s.tr3('явка', 'ҳозирӣ', 'attend.'),
                              style: TextStyle(
                                  fontSize: 10, color: context.inkSubtle)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Группы центра + ближайшее занятие.
class AdminGroupsScreen extends StatelessWidget {
  const AdminGroupsScreen({super.key, required this.appState});
  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return _AsyncSection<List<CenterGroupHealth>>(
      title: s.tr3('Группы и расписание', 'Гурӯҳҳо ва ҷадвал', 'Groups & schedule'),
      load: appState.listCenterGroups,
      builder: (context, groups) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                  child: Text(s.tr3('Групп нет', 'Гурӯҳ нест', 'No groups'))),
            )
          else
            PaginatedSection<CenterGroupHealth>(
              items: groups,
              itemBuilder: (context, g, _) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(g.groupName,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700)),
                            ),
                            Text('${g.membersCount}/${g.capacity}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text('${g.courseName} · ${g.branchName}',
                            style: TextStyle(
                                fontSize: 12, color: context.inkSubtle)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(Icons.person_outline,
                                size: 15, color: context.inkSubtle),
                            const SizedBox(width: 4),
                            Text(g.teacherName,
                                style: const TextStyle(fontSize: 12)),
                            const Spacer(),
                            Icon(Icons.schedule,
                                size: 15, color: context.inkSubtle),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(g.nextLessonLabel,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ],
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

/// Штат центра (преподаватели), просмотр.
class AdminStaffScreen extends StatelessWidget {
  const AdminStaffScreen({super.key, required this.appState});
  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return _AsyncSection<List<CenterStaffRow>>(
      title: s.tr3('Штат (преподаватели)', 'Кормандон', 'Staff'),
      load: appState.listCenterStaff,
      builder: (context, staff) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (staff.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                  child: Text(s.tr3('Нет данных', 'Маълумот нест', 'No data'))),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: PaginatedSection<CenterStaffRow>(
                  items: staff,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, t, _) => ListTile(
                    leading: CircleAvatar(
                      backgroundColor: context.infoBg,
                      child: Icon(Icons.school_outlined,
                          color: context.infoFg),
                    ),
                    title: Text(t.name,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${t.subjects}\n${t.branchName}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    isThreeLine: true,
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('${t.groupsCount}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 16)),
                        Text(s.tr3('групп', 'гурӯҳ', 'groups'),
                            style: TextStyle(
                                fontSize: 10, color: context.inkSubtle)),
                      ],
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

/// Сводка NPS центра: средняя, распределение, последние отзывы.
class AdminNpsScreen extends StatelessWidget {
  const AdminNpsScreen({super.key, required this.appState});
  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return _AsyncSection<CenterNpsSummary>(
      title: s.tr3('Оценки центра (NPS)', 'Баҳои марказ (NPS)', 'Center NPS'),
      load: appState.loadCenterNps,
      builder: (context, nps) {
        final cs = Theme.of(context).colorScheme;
        final maxBucket = nps.distribution.isEmpty
            ? 1
            : nps.distribution.reduce((a, b) => a > b ? a : b);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(nps.average.toStringAsFixed(1),
                            style: const TextStyle(
                                fontSize: 34, fontWeight: FontWeight.w800)),
                        Row(
                          children: [
                            for (var i = 1; i <= 5; i++)
                              Icon(
                                i <= nps.average.round()
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                color: context.warningFg,
                                size: 18,
                              ),
                          ],
                        ),
                        Text(
                          s.tr3('${nps.total} ответов', '${nps.total} ҷавоб',
                              '${nps.total} responses'),
                          style: TextStyle(
                              fontSize: 12, color: context.inkSubtle),
                        ),
                      ],
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        children: [
                          for (var star = 5; star >= 1; star--)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  Text('$star',
                                      style: const TextStyle(fontSize: 11)),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: LinearProgressIndicator(
                                        value: maxBucket == 0
                                            ? 0
                                            : nps.distribution[star - 1] /
                                                maxBucket,
                                        minHeight: 7,
                                        color: context.accent,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text('${nps.distribution[star - 1]}',
                                      style: const TextStyle(fontSize: 11)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              s.tr3('Последние отзывы', 'Шарҳҳои охирин', 'Recent reviews'),
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: cs.onSurface),
            ),
            const SizedBox(height: 8),
            for (final c in nps.comments)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            for (var i = 1; i <= 5; i++)
                              Icon(
                                i <= c.stars
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                color: context.warningFg,
                                size: 15,
                              ),
                            const Spacer(),
                            Text(s.formatDate(c.at),
                                style: TextStyle(
                                    fontSize: 11, color: context.inkSubtle)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(c.comment, style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Начисления и долги учеников центра (обзор задолженности для админа).
class AdminChargesScreen extends StatefulWidget {
  const AdminChargesScreen({super.key, required this.appState});
  final AppState appState;

  @override
  State<AdminChargesScreen> createState() => _AdminChargesScreenState();
}

class _AdminChargesScreenState extends State<AdminChargesScreen> {
  bool _debtorsOnly = false;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return _AsyncSection<List<CenterChargeRow>>(
      title: s.tr3('Начисления и долги', 'Ҳисобҳо ва қарзҳо', 'Charges & debts'),
      load: widget.appState.listCenterCharges,
      builder: (context, rows) {
        final debtors = rows.where((r) => !r.paid).toList();
        final totalDebt =
            debtors.fold<int>(0, (sum, r) => sum + r.amountDirams);
        final shown = _debtorsOnly ? debtors : rows;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr3('Долг по центру', 'Қарзи марказ',
                                'Center debt'),
                            style: TextStyle(
                                fontSize: 12, color: context.inkSubtle),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            Dirams.format(totalDebt,
                                currencyLabel: s.somoniShort),
                            style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: context.dangerFg),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      children: [
                        Text('${debtors.length}',
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w800)),
                        Text(s.tr3('должников', 'қарздор', 'debtors'),
                            style: TextStyle(
                                fontSize: 11, color: context.inkSubtle)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                FilterChip(
                  label: Text(s.tr3('Только должники', 'Танҳо қарздорон',
                      'Debtors only')),
                  selected: _debtorsOnly,
                  onSelected: (v) => setState(() => _debtorsOnly = v),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                    child: Text(s.tr3('Нет записей', 'Сабт нест', 'No records'))),
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: PaginatedSection<CenterChargeRow>(
                    items: shown,
                    resetKey: _debtorsOnly,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, r, _) => ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            r.paid ? context.successBg : context.dangerBg,
                        child: Icon(
                          r.paid ? Icons.check : Icons.schedule,
                          color: r.paid ? context.successFg : context.dangerFg,
                          size: 18,
                        ),
                      ),
                      title: Text(r.childName,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('${r.groupName} · ${r.period}',
                          style: const TextStyle(fontSize: 12)),
                      trailing: Text(
                        Dirams.format(r.amountDirams,
                            currencyLabel: s.somoniShort),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: r.paid ? context.successFg : context.dangerFg,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
