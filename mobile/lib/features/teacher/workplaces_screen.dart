import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/auth_models.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// «Где я работаю»: все центры преподавателя (из членств сессии, без запросов) и филиалы каждого центра.
/// Филиалы грузятся лениво при раскрытии карточки: 1 запрос на центр, дальше из кеша
/// (`TeachingOverviewService.branchesOf`). Расстояние до филиала не показываем: геоданные
/// есть только у активной смены, а запрашивать геопозицию ради списка избыточно.
class WorkplacesScreen extends StatefulWidget {
  const WorkplacesScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<WorkplacesScreen> createState() => _WorkplacesScreenState();
}

class _WorkplacesScreenState extends State<WorkplacesScreen> {
  int _epoch = 0;

  Future<void> _refresh() async {
    widget.appState.teaching.invalidateBranches();
    setState(() => _epoch++);
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final centers = widget.appState.teaching.teacherMemberships();
    final currentId = widget.appState.session?.tenantId;

    return Scaffold(
      appBar: AppBar(title: Text(s.workplacesTitle)),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (centers.isEmpty)
              EmptyStateIllustration(
                title: s.workplacesTitle,
                subtitle: s.workplacesEmpty,
              )
            else ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  s.workplacesCount(centers.length),
                  style: const TextStyle(color: LiniyaColors.slate500),
                ),
              ),
              for (final m in centers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _WorkplaceCard(
                    key: ValueKey('wp-${m.tenantId}-$_epoch'),
                    appState: widget.appState,
                    membership: m,
                    isCurrent: m.tenantId == currentId,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WorkplaceCard extends StatefulWidget {
  const _WorkplaceCard({
    super.key,
    required this.appState,
    required this.membership,
    required this.isCurrent,
  });

  final AppState appState;
  final Membership membership;
  final bool isCurrent;

  @override
  State<_WorkplaceCard> createState() => _WorkplaceCardState();
}

class _WorkplaceCardState extends State<_WorkplaceCard> {
  Future<List<BranchPoint>>? _branches;

  void _load() {
    setState(() {
      _branches = widget.appState.teaching.branchesOf(widget.membership.tenantId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final m = widget.membership;
    return Card(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: const Icon(Icons.apartment_outlined),
        title: Text(m.tenantName,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Wrap(
          spacing: 6,
          children: [
            Text(s.roleName(m.role)),
            if (widget.isCurrent)
              Text(
                '· ${s.workplaceCurrent}',
                style: const TextStyle(
                  color: LiniyaColors.emerald700,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        onExpansionChanged: (open) {
          if (open && _branches == null) _load();
        },
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FutureBuilder<List<BranchPoint>>(
            future: _branches,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snap.hasError) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatUserError(snap.error!, s),
                      style: const TextStyle(color: LiniyaColors.red700),
                    ),
                    TextButton(onPressed: _load, child: Text(s.retry)),
                  ],
                );
              }
              final list = snap.data ?? const <BranchPoint>[];
              if (list.isEmpty) {
                return Text(s.workplaceNoBranches);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.workplaceBranches,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: LiniyaColors.slate500)),
                  const SizedBox(height: 4),
                  for (final b in list)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.place_outlined, size: 20),
                      title: Text(b.name),
                      subtitle: b.address.isEmpty ? null : Text(b.address),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Пункт входа для профиля преподавателя.
class WorkplacesEntryTile extends StatelessWidget {
  const WorkplacesEntryTile({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final n = appState.teaching.teacherMemberships().length;
    return ListTile(
      leading: Icon(Icons.apartment_outlined,
          color: Theme.of(context).colorScheme.primary),
      title: Text(s.workplacesTitle),
      subtitle: Text(s.workplacesCount(n)),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WorkplacesScreen(appState: appState),
        ),
      ),
    );
  }
}
