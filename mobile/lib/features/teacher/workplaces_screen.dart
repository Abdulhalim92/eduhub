import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/auth_models.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import '../shared/staff_invitations_screen.dart';
import 'center_switcher.dart';

/// «Где я работаю»: все центры преподавателя (из членств сессии, без запросов),
/// входящие приглашения в штат и филиалы каждого центра.
/// Филиалы грузятся лениво при раскрытии карточки: 1 запрос на центр, дальше из кеша
/// (`TeachingOverviewService.branchesOf`).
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
    final invites = widget.appState.pendingStaffInvitationsCount;

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.centersAndRoles,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: _list(context, s, centers, currentId, invites)),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, AppStrings s, List<Membership> centers,
      int? currentId, int invites) {
    final memberships = widget.appState.session?.memberships ?? const [];
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (invites > 0) ...[
            LiniyaRowCard(
              key: const Key('workplacesInvitationBanner'),
              title: s.newStaffInvitationBanner(invites),
              background: context.infoBg,
              leading: LiniyaIconBox(
                icon: Icons.mark_email_unread_outlined,
                background: Theme.of(context).colorScheme.surface,
                foreground: context.infoFg,
              ),
              onTap: () => pushInTab<void>(
                context,
                (_) => StaffInvitationsScreen(
                    appState: widget.appState, mint: true),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (centers.isEmpty)
            EmptyStateIllustration(
              title: s.workplacesTitle,
              subtitle: s.workplacesEmpty,
            )
          else ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                s.myCentersCount(centers.length),
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: context.ink),
              ),
            ),
            for (final m in centers)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _WorkplaceCard(
                  key: ValueKey('wp-${m.tenantId}-$_epoch'),
                  appState: widget.appState,
                  membership: m,
                  roles: {
                    for (final x in memberships)
                      if (x.tenantId == m.tenantId) s.roleName(x.role),
                  }.join(', '),
                  isCurrent: m.tenantId == currentId,
                ),
              ),
            Text(s.switchRoleNote,
                style: TextStyle(
                    fontSize: 12, height: 1.4, color: context.inkSubtle)),
            if (memberships.length > 1) ...[
              const SizedBox(height: 12),
              LiniyaButton.secondary(
                key: const Key('switchWorkRole'),
                label: s.switchWorkRole,
                expanded: true,
                onPressed: widget.appState.beginMembershipSwitch,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _WorkplaceCard extends StatefulWidget {
  const _WorkplaceCard({
    super.key,
    required this.appState,
    required this.membership,
    required this.roles,
    required this.isCurrent,
  });

  final AppState appState;
  final Membership membership;

  /// Роли аккаунта в этом центре через запятую.
  final String roles;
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
    final currentGroups = widget.isCurrent ? widget.appState.groups.length : 0;
    return Card(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: LiniyaAvatar(name: m.tenantName, size: 44),
        title: Text(m.tenantName,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Wrap(
          spacing: 6,
          children: [
            Text(widget.roles.isEmpty ? s.roleName(m.role) : widget.roles),
            if (widget.isCurrent)
              Text(
                currentGroups > 0
                    ? '· ${s.workplaceCurrent} · $currentGroups ${s.tr3('гр.', 'гур.', 'grp.')}'
                    : '· ${s.workplaceCurrent}',
                style: TextStyle(
                  color: context.successFg,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        trailing: widget.isCurrent
            ? StatusPill(
                status: LiniyaStatus.success, label: s.centerActivePill)
            : null,
        onExpansionChanged: (open) {
          if (open && _branches == null) _load();
        },
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.isCurrent)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton.icon(
                key: Key('switch-to-${m.tenantId}'),
                onPressed: () async {
                  await switchCenterWithFeedback(
                      context, widget.appState, m.tenantId);
                  if (context.mounted) Navigator.of(context).maybePop();
                },
                icon: const Icon(Icons.swap_horiz),
                label: Text(s.switchToCenterAction),
              ),
            ),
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
                      style: TextStyle(color: context.dangerFg),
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
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: context.inkSubtle)),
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
