import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/journal_models.dart';
import '../../data/models/teaching_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'groups_screen.dart';

/// «Мои группы» по всем центрам: центр → филиал → группа, фильтры по центру/филиалу и поиск.
/// Данные: по одному запросу групп на центр параллельно, кеш 60 с (`TeachingOverviewService`),
/// pull-to-refresh форсирует перезагрузку. Названия филиалов берутся из самих групп (без доп. запросов).
class AllCentersGroupsScreen extends StatefulWidget {
  const AllCentersGroupsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<AllCentersGroupsScreen> createState() => _AllCentersGroupsScreenState();
}

class _AllCentersGroupsScreenState extends State<AllCentersGroupsScreen> {
  List<CenterGroups>? _data;
  bool _loading = true;
  int? _centerFilter;
  String? _branchFilter;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() => _loading = true);
    final data =
        await widget.appState.teaching.groupsAcrossCenters(force: force);
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  bool _matches(TeacherGroup g) {
    if (_branchFilter != null && g.branch != _branchFilter) return false;
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return g.name.toLowerCase().contains(q) ||
        g.course.toLowerCase().contains(q) ||
        g.branch.toLowerCase().contains(q);
  }

  Future<void> _open(CenterGroups center, TeacherGroup g) async {
    final s = L10n.of(context);
    final app = widget.appState;
    if (center.centerId == app.session?.tenantId) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => GroupDetailScreen(appState: app, group: g),
        ),
      );
      return;
    }
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.switchCenterTitle),
        content: Text(s.switchCenterBody(center.centerName)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.switchCenterAction)),
        ],
      ),
    );
    if (go != true || !mounted) return;
    final nav = Navigator.of(context);
    final target = app.teaching
        .teacherMemberships()
        .firstWhere((m) => m.tenantId == center.centerId);
    try {
      await app.selectMembership(target);
      nav.popUntil((r) => r.isFirst);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final data = _data;
    final centersAll = data ?? const <CenterGroups>[];
    final visibleCenters = [
      for (final c in centersAll)
        if (_centerFilter == null || c.centerId == _centerFilter) c,
    ];
    final branchOptions = <String>{
      for (final c in visibleCenters)
        for (final g in c.groups) g.branch,
    }.toList()
      ..sort();
    final total = visibleCenters.fold<int>(
        0, (n, c) => n + c.groups.where(_matches).length);

    return Scaffold(
      appBar: AppBar(title: Text(s.allGroupsTitle)),
      body: RefreshIndicator(
        onRefresh: () => _load(force: true),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: s.groupsSearchHint,
                prefixIcon: const Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text(s.allCentersChip),
                    selected: _centerFilter == null,
                    onSelected: (_) => setState(() {
                      _centerFilter = null;
                      _branchFilter = null;
                    }),
                  ),
                  for (final c in centersAll) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(c.centerName),
                      selected: _centerFilter == c.centerId,
                      onSelected: (_) => setState(() {
                        _centerFilter = c.centerId;
                        _branchFilter = null;
                      }),
                    ),
                  ],
                ],
              ),
            ),
            if (branchOptions.length > 1) ...[
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text(s.allBranchesChip),
                      selected: _branchFilter == null,
                      onSelected: (_) => setState(() => _branchFilter = null),
                    ),
                    for (final b in branchOptions) ...[
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(b),
                        selected: _branchFilter == b,
                        onSelected: (_) => setState(() => _branchFilter = b),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_loading && data == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              Text(
                s.groupsTotal(total),
                style: const TextStyle(color: LiniyaColors.slate500),
              ),
              const SizedBox(height: 8),
              if (total == 0 && visibleCenters.every((c) => c.error == null))
                EmptyStateIllustration(
                  title: s.groupsNotFound,
                  subtitle: s.groupsNotFoundHint,
                ),
              for (final c in visibleCenters) ..._centerSection(s, c),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _centerSection(AppStrings s, CenterGroups c) {
    final groups = c.groups.where(_matches).toList();
    final isCurrent = c.centerId == widget.appState.session?.tenantId;
    final byBranch = <String, List<TeacherGroup>>{};
    for (final g in groups) {
      byBranch.putIfAbsent(g.branch, () => []).add(g);
    }
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 6),
        child: Row(
          children: [
            const Icon(Icons.apartment_outlined, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${c.centerName} · ${groups.length}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
            if (isCurrent)
              Text(s.workplaceCurrent,
                  style: const TextStyle(
                      color: LiniyaColors.emerald700,
                      fontWeight: FontWeight.w600,
                      fontSize: 12)),
          ],
        ),
      ),
      if (c.error != null)
        Card(
          child: ListTile(
            leading:
                const Icon(Icons.error_outline, color: LiniyaColors.red700),
            title: Text(s.groupsCenterFailed(c.centerName)),
            subtitle: Text(formatUserError(c.error!, s)),
            trailing: TextButton(
                onPressed: () => _load(force: true), child: Text(s.retry)),
          ),
        ),
      for (final e in byBranch.entries) ...[
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 4, bottom: 4),
          child: Text(
            '${e.key} · ${e.value.length}',
            style: const TextStyle(
                fontWeight: FontWeight.w600, color: LiniyaColors.slate500),
          ),
        ),
        for (final g in e.value)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: () => _open(c, g),
              title: Text(g.name,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                '${g.course}\n${g.scheduleLabel} · ${g.startTime}–${g.endTime}',
              ),
              isThreeLine: true,
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${g.membersCount}/${g.capacity}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(s.studentsShort,
                      style: const TextStyle(
                          fontSize: 11, color: LiniyaColors.slate500)),
                  if (g.isSubstitution)
                    Text(s.substitutionBadge,
                        style: const TextStyle(
                            fontSize: 11, color: LiniyaColors.amber700)),
                ],
              ),
            ),
          ),
      ],
    ];
  }
}

/// Кнопка входа на экран «все центры» для вкладки «Группы».
class AllGroupsEntryCard extends StatelessWidget {
  const AllGroupsEntryCard({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final n = appState.teaching.teacherMemberships().length;
    if (n < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: ListTile(
          leading: const Icon(Icons.hub_outlined),
          title: Text(s.allGroupsEntry),
          subtitle: Text(s.workplacesCount(n)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AllCentersGroupsScreen(appState: appState),
            ),
          ),
        ),
      ),
    );
  }
}
