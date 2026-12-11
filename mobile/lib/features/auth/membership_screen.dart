import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/design/design.dart';
import '../../app/widgets.dart';
import '../../core/error/api_error.dart';
import '../../data/models/auth_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../shared/staff_invitations_screen.dart';

/// Экран выбора учебного центра и роли после входа по телефону (BR-035, BR-040, NFR-CLI-020).
class MembershipScreen extends StatefulWidget {
  const MembershipScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<MembershipScreen> createState() => _MembershipScreenState();
}

class _MembershipScreenState extends State<MembershipScreen> {
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Приглашения нужны и тем, у кого пока нет ни одной активной роли.
    widget.appState.loadStaffInvitations().catchError((_) => <StaffInvitation>[]);
  }

  Future<void> _pick(Membership m) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.appState.selectMembership(m);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Роль показана один раз; если у неё несколько центров, сначала выбираем центр.
  Future<void> _onRoleTap(Membership m, List<Membership> centers) async {
    if (centers.length <= 1) return _pick(m);
    final chosen = await _chooseCenter(centers);
    if (chosen != null && mounted) await _pick(chosen);
  }

  Future<Membership?> _chooseCenter(List<Membership> centers) {
    final s = L10n.of(context);
    final prev = widget.appState.previousSession;
    return showModalBottomSheet<Membership>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                s.chooseCenterTitle,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            for (final c in centers)
              ListTile(
                key: Key('center-${c.tenantId}'),
                leading: const Icon(Icons.apartment_outlined),
                title: Text(c.tenantName),
                trailing: (prev != null &&
                        prev.role == c.role &&
                        prev.tenantId == c.tenantId)
                    ? Icon(Icons.check_circle, color: ctx.successFg)
                    : const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(ctx).pop(c),
              ),
          ],
        ),
      ),
    );
  }

  IconData _iconForRole(String role) {
    switch (role) {
      case 'teacher':
        return Icons.co_present_outlined;
      case 'parent':
        return Icons.family_restroom_outlined;
      case 'student':
        return Icons.backpack_outlined;
      default:
        return Icons.badge_outlined;
    }
  }

  String _roleHint(String role) {
    switch (role) {
      case 'teacher':
        return 'Начало урока с таймером, электронный журнал, тесты и ведомость';
      case 'parent':
        return 'Посещаемость и оценки детей, баланс и оплата счетов';
      case 'student':
        return 'Расписание, прохождение тестов, материалы и баллы';
      default:
        return 'Рабочее пространство учебного центра';
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final app = widget.appState;
    final list = app.uniquePendingRoleMemberships;

    final switching = widget.appState.isSwitchingMembership;
    return PopScope(
      // Системная «Назад» при смене роли возвращает в кабинет, а не закрывает приложение.
      canPop: !switching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) widget.appState.cancelMembershipSwitch();
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(s.selectMembershipTitle),
        leading: switching
            ? IconButton(
                onPressed: _busy ? null : widget.appState.cancelMembershipSwitch,
                icon: const Icon(Icons.arrow_back),
                tooltip: s.back,
              )
            : null,
        actions: [
          if (!switching)
            IconButton(
              onPressed:
                  _busy ? null : widget.appState.cancelMembershipSelection,
              icon: const Icon(Icons.logout),
              tooltip: s.logout,
            ),
        ],
      ),
      body: SoftPageBackdrop(
        imageAsset: LiniyaAssets.heroCampus,
        veilOpacity: 0.90,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              HeroImageBanner(
                imageAsset: LiniyaAssets.bgAbstract,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Единый профиль «Линия»',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.selectMembershipSubtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.85),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (app.pendingStaffInvitationsCount > 0) ...[
                Card(
                  key: const Key('invitationBanner'),
                  color: context.infoBg,
                  child: ListTile(
                    leading: Icon(Icons.mark_email_unread_outlined,
                        color: context.infoFg),
                    title: Text(
                      s.newStaffInvitationBanner(app.pendingStaffInvitationsCount),
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: context.infoFg),
                    ),
                    trailing: Icon(Icons.chevron_right, color: context.infoFg),
                    onTap: _busy
                        ? null
                        : () => Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => StaffInvitationsScreen(appState: app),
                            )),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.dangerBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.dangerFg.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(color: context.dangerFg),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (list.isEmpty)
                EmptyStateIllustration(
                  title: s.noMemberships,
                  subtitle: 'Обратитесь к администратору учебного центра.',
                )
              else
                ...list.map((m) {
                  final isTeacher = m.role == 'teacher';
                  final centers =
                      app.centersForRole(m.role, source: app.pendingMemberships);
                  final multi = centers.length > 1;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        leading: CircleAvatar(
                          radius: 24,
                          backgroundColor:
                              isTeacher ? context.successBg : context.infoBg,
                          child: Icon(
                            _iconForRole(m.role),
                            color:
                                isTeacher ? context.successFg : context.infoFg,
                          ),
                        ),
                        title: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              multi ? s.roleName(m.role) : m.tenantName,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: context.ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            StatusPill(
                              status: isTeacher
                                  ? LiniyaStatus.success
                                  : LiniyaStatus.info,
                              label: multi
                                  ? s.roleCentersCount(centers.length)
                                  : s.roleName(m.role),
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _roleHint(m.role),
                            style: TextStyle(
                              fontSize: 12,
                              color: context.inkSubtle,
                            ),
                          ),
                        ),
                        trailing: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.chevron_right),
                        onTap: _busy ? null : () => _onRoleTap(m, centers),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    ));
  }
}
