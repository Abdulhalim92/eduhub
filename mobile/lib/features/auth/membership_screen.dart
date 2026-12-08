import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/design/design.dart';
import '../../app/widgets.dart';
import '../../core/error/api_error.dart';
import '../../data/models/auth_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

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
        return 'Смена по GPS, электронный журнал, тесты и ведомость';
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
    final list = widget.appState.pendingMemberships;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.selectMembershipTitle),
        actions: [
          IconButton(
            onPressed: _busy ? null : widget.appState.cancelMembershipSelection,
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
                              m.tenantName,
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
                              label: s.roleName(m.role),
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
                        onTap: _busy ? null : () => _pick(m),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}
