import 'package:flutter/material.dart';

import '../../app/theme.dart';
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
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              s.selectMembershipSubtitle,
              style: const TextStyle(
                fontSize: 14,
                color: LiniyaColors.slate700,
              ),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: LiniyaColors.red50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: LiniyaColors.red200),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: LiniyaColors.red700),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (list.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    s.noMemberships,
                    style: const TextStyle(color: LiniyaColors.slate500),
                  ),
                ),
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
                        vertical: 8,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: isTeacher
                            ? LiniyaColors.emerald100
                            : LiniyaColors.brandSubtle,
                        child: Icon(
                          _iconForRole(m.role),
                          color: isTeacher
                              ? LiniyaColors.emerald700
                              : LiniyaColors.brandDark,
                        ),
                      ),
                      title: Text(
                        m.tenantName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: LiniyaColors.heading,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: isTeacher
                                    ? LiniyaColors.emerald50
                                    : LiniyaColors.slate100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                s.roleName(m.role),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isTeacher
                                      ? LiniyaColors.emerald800
                                      : LiniyaColors.slate700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      trailing: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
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
    );
  }
}
