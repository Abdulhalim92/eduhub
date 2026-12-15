import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/design/paginated_list.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/auth_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';

/// Приглашения в штат центров (CTR-STF-010, SYS-ACC-040, BR-041).
/// Приглашение привязано к аккаунту, а не к роли: родителя или преподавателя могут
/// позвать кассиром или администратором в другой центр.
class StaffInvitationsScreen extends StatefulWidget {
  const StaffInvitationsScreen({
    super.key,
    required this.appState,
    this.mint = false,
  });

  final AppState appState;

  /// Оформление кабинета преподавателя: мятная шапка вместо `AppBar`.
  final bool mint;

  @override
  State<StaffInvitationsScreen> createState() => _StaffInvitationsScreenState();
}

class _StaffInvitationsScreenState extends State<StaffInvitationsScreen> {
  bool _loading = true;
  String? _error;
  int? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.appState.loadStaffInvitations();
    } catch (e) {
      if (mounted) _error = formatUserError(e, L10n.of(context));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _accept(StaffInvitation i) async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyId = i.id);
    try {
      await widget.appState.respondStaffInvitation(i.id, accept: true);
      if (!mounted) return;
      final signedIn = widget.appState.session != null;
      messenger.showSnackBar(
        SnackBar(
          content: Text(s.invitationAcceptedMsg(i.tenantName)),
          action: signedIn
              ? SnackBarAction(
                  label: s.openCabinetAction,
                  onPressed: () => _openCabinet(i.role),
                )
              : null,
        ),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  /// Открывает выбор роли, отфильтрованный по роли приглашения.
  void _openCabinet(String role) {
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    widget.appState.beginMembershipSwitch(roleFilter: role);
  }

  Future<void> _decline(StaffInvitation i) async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.invitationDeclineTitle),
        content: Text(s.invitationDeclineBody(i.tenantName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          TextButton(
            key: const Key('confirmDecline'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.declineInvitation),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busyId = i.id);
    try {
      await widget.appState.respondStaffInvitation(i.id, accept: false);
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final body = AnimatedBuilder(
        animation: widget.appState,
        builder: (context, _) {
          final all = widget.appState.staffInvitations;
          final now = DateTime.now();
          // Активные — по ближайшему сроку; остальное (принято, отклонено, отозвано,
          // истекло) — в «Обработанных», новые сверху.
          final pending = all.where((i) => i.isActionableAt(now)).toList()
            ..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));
          final done = all.where((i) => !i.isActionableAt(now)).toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_loading && all.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null && all.isEmpty)
                  Column(
                    children: [
                      Text(_error!, style: TextStyle(color: context.dangerFg)),
                      TextButton(onPressed: _load, child: Text(s.retry)),
                    ],
                  )
                else if (pending.isEmpty)
                  EmptyStateIllustration(
                    title: s.staffInvitationsTitle,
                    subtitle: s.staffInvitationsEmpty,
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      s.staffInvitationsPendingLabel(pending.length),
                      style: TextStyle(color: context.inkSubtle),
                    ),
                  ),
                  PaginatedSection<StaffInvitation>(
                    items: pending,
                    itemBuilder: (context, i, _) => _InvitationCard(
                      invitation: i,
                      busy: _busyId == i.id,
                      onAccept: () => _accept(i),
                      onDecline: () => _decline(i),
                    ),
                  ),
                ],
                if (done.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    s.invitationHistoryTitle,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: context.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  PaginatedSection<StaffInvitation>(
                    items: done,
                    itemBuilder: (context, i, _) => _InvitationCard(
                      invitation: i,
                      busy: false,
                      onAccept: null,
                      onDecline: null,
                    ),
                  ),
                ],
                if (widget.mint) ...[
                  const SizedBox(height: 16),
                  Text(s.invitationsRightsNote,
                      style: TextStyle(fontSize: 12, color: context.inkSubtle)),
                ],
              ],
            ),
          );
        },
      );
    if (!widget.mint) {
      return Scaffold(
        appBar: AppBar(title: Text(s.staffInvitationsTitle)),
        body: body,
      );
    }
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.staffInvitationsTitle,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({
    required this.invitation,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
  });

  final StaffInvitation invitation;
  final bool busy;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final i = invitation;
    final now = DateTime.now();
    final left = i.expiresAt.difference(now);
    final actionable = i.isActionableAt(now);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        key: Key('invitation-${i.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.apartment_outlined),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      i.tenantName,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  StatusPill(
                    status: LiniyaStatus.info,
                    label: s.roleName(i.role),
                  ),
                  if (i.isAccepted)
                    StatusPill(
                      status: LiniyaStatus.success,
                      label: s.invitationAcceptedPill,
                    ),
                  if (i.isDeclined)
                    StatusPill(
                      status: LiniyaStatus.archived,
                      label: s.invitationDeclinedPill,
                    ),
                  if (i.isRevoked)
                    StatusPill(
                      status: LiniyaStatus.danger,
                      label: s.invitationRevokedPill,
                    ),
                  if (i.isExpiredAt(now))
                    StatusPill(
                      status: LiniyaStatus.late,
                      label: s.invitationExpiredPill,
                    ),
                  if (actionable)
                    StatusPill(
                      status: LiniyaStatus.warning,
                      label: s.invitationExpiry(left),
                    ),
                ],
              ),
              if (i.branchName.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(i.branchName,
                    style: TextStyle(fontSize: 13, color: context.inkSubtle)),
              ],
              const SizedBox(height: 4),
              Text(s.invitedByLabel(i.invitedBy),
                  style: TextStyle(fontSize: 12, color: context.inkSubtle)),
              if (i.comment.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(i.comment, style: const TextStyle(fontSize: 13)),
              ],
              if (actionable) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        key: Key('decline-${i.id}'),
                        onPressed: busy ? null : onDecline,
                        child: Text(s.declineInvitation),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        key: Key('accept-${i.id}'),
                        onPressed: busy ? null : onAccept,
                        child: busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(s.acceptInvitation),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
