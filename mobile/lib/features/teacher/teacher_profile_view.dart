import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../core/salary/salary_calc.dart';
import '../../data/models/auth_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import '../shared/profile_avatar.dart';
import '../shared/profile_edit_screen.dart';
import '../shared/staff_invitations_screen.dart';
import 'salary_income_screen.dart';
import 'salary_payouts_screen.dart';
import 'salary_statement_blocks.dart';
import 'teacher_help_screen.dart';
import 'teacher_header_parts.dart';
import 'teacher_logout_screen.dart';
import 'teacher_notification_settings_screen.dart';
import 'teacher_profile_parts.dart';
import 'workplaces_screen.dart';

/// Вкладка «Профиль» кабинета преподавателя (эскиз Profile): мятная шапка с
/// аватаром и именем, плитки группы / ученики / оценка родителей, карточка
/// «Доходы · месяц», блок «Аккаунт», язык и тема, выход. Все вложенные экраны
/// открываются внутри вкладки: нижнее меню остаётся видно.
class TeacherProfileView extends StatefulWidget {
  const TeacherProfileView({
    super.key,
    required this.appState,
    this.shell,
    this.banner,
    this.infoCard = const [],
    this.onChangePassword,
    this.onSessions,
    this.onDataSource,
  });

  final AppState appState;
  final TabbedShellController? shell;

  /// Предупреждение «смените временный пароль», если нужно.
  final Widget? banner;

  /// Карточка с заполненными полями профиля (пустая, пока ничего не указано).
  final List<Widget> infoCard;

  final VoidCallback? onChangePassword;
  final VoidCallback? onSessions;
  final VoidCallback? onDataSource;

  @override
  State<TeacherProfileView> createState() => _TeacherProfileViewState();
}

class _TeacherProfileViewState extends State<TeacherProfileView> {
  CenterForecast? _forecast;
  int _request = 0;

  AppState get _app => widget.appState;

  @override
  void initState() {
    super.initState();
    _loadForecast();
  }

  /// Прогноз месяца по текущему центру; без него карточка показывает только начисленное.
  Future<void> _loadForecast() async {
    final ticket = ++_request;
    final centerId = _app.session?.tenantId;
    try {
      final f = await _app.teaching.monthForecast();
      if (!mounted || ticket != _request) return;
      CenterForecast? mine;
      for (final c in f.centers) {
        if (c.centerId == centerId) mine = c;
      }
      setState(() => _forecast = mine);
    } catch (_) {
      // Прогноз — дополнение: без него показываем начисленное.
    }
  }

  int get _accruedThisMonth {
    final now = DateTime.now();
    return _app.accruals
        .where((a) => a.at.year == now.year && a.at.month == now.month)
        .fold<int>(0, (sum, a) => sum + a.amountDirams);
  }

  void _open(WidgetBuilder b) => pushInTab<void>(context, b);

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final sess = _app.session!;
    final invites = _app.pendingStaffInvitationsCount;
    final memberships = sess.memberships;
    final centers = {for (final m in memberships) m.tenantId}.length;
    final name =
        _app.effectiveName.isNotEmpty ? _app.effectiveName : sess.phone;
    final students = _app.groups.fold<int>(0, (n, g) => n + g.students.length);
    final now = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiniyaMintHeader(
          title: s.tabProfile,
          subtitleWidget: TeacherCenterSubtitle(appState: _app),
          actions: [TeacherHeaderActions(appState: _app, shell: widget.shell)],
          extra: _hero(s, sess, name),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              if (widget.banner != null) ...[
                widget.banner!,
                const SizedBox(height: 12),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: LiniyaStatTile(
                      key: const Key('profileStatGroups'),
                      value: '${_app.groups.length}',
                      label: s.statGroupsLabel(_app.groups.length),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LiniyaStatTile(
                      key: const Key('profileStatStudents'),
                      value: '$students',
                      label: s.statStudentsLabel(students),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LiniyaStatTile(
                      key: const Key('profileStatRating'),
                      // Оценки родителей преподавателю в данных нет: показываем прочерк.
                      value: '—',
                      valueColor: context.warningFg,
                      label: s.statParentRating,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _incomeCard(s, now),
              if (widget.infoCard.isNotEmpty) ...widget.infoCard,
              const SizedBox(height: 8),
              ProfileSectionTitle(s.accountSection),
              LiniyaRowCard(
                key: const Key('centersTile'),
                title: s.centersAndRoles,
                subtitle: s.centersRolesSub(centers, memberships.length),
                leading: const LiniyaIconBox(icon: Icons.apartment_outlined),
                onTap: () => _open((_) => WorkplacesScreen(appState: _app)),
              ),
              const SizedBox(height: 10),
              LiniyaRowCard(
                key: const Key('invitationsTile'),
                title: s.invitationsFromCenters,
                subtitle:
                    invites > 0 ? s.invitationsAwaiting : s.invitationsNone,
                leading: const LiniyaIconBox(icon: Icons.mail_outline_rounded),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (invites > 0) ...[
                      CountBadge(
                          key: const Key('invitationsBadge'), count: invites),
                      const SizedBox(width: 6),
                    ],
                    Icon(Icons.chevron_right_rounded,
                        size: 22, color: context.inkSubtle),
                  ],
                ),
                onTap: () => _open(
                    (_) => StaffInvitationsScreen(appState: _app, mint: true)),
              ),
              const SizedBox(height: 10),
              LiniyaRowCard(
                key: const Key('notifSettingsTile'),
                title: s.notifSettingsRow,
                subtitle: s.notifSettingsRowSub,
                leading:
                    const LiniyaIconBox(icon: Icons.notifications_none_rounded),
                onTap: () => _open(
                    (_) => TeacherNotificationSettingsScreen(appState: _app)),
              ),
              const SizedBox(height: 10),
              LiniyaRowCard(
                key: const Key('helpTile'),
                title: s.helpRow,
                subtitle: s.helpRowSub,
                leading: const LiniyaIconBox(icon: Icons.shield_outlined),
                onTap: () => _open((_) => TeacherHelpScreen(appState: _app)),
              ),
              const SizedBox(height: 14),
              _languageThemeCard(s),
              const SizedBox(height: 14),
              ProfileSectionTitle(s.securitySection),
              LiniyaRowCard(
                key: const Key('changePasswordTile'),
                title: s.changePassword,
                subtitle:
                    s.tr('Обновить пароль входа', 'Навсозии рамзи воридшавӣ'),
                leading: const LiniyaIconBox(icon: Icons.lock_reset_outlined),
                onTap: widget.onChangePassword,
              ),
              const SizedBox(height: 10),
              LiniyaRowCard(
                key: const Key('activeSessionsTile'),
                title: s.activeSessionsTitle,
                subtitle: s.tr('Устройства и завершение других сеансов',
                    'Дастгоҳҳо ва пӯшидани сеансҳо'),
                leading: const LiniyaIconBox(icon: Icons.devices_outlined),
                onTap: widget.onSessions,
              ),
              const SizedBox(height: 10),
              LiniyaRowCard(
                key: const Key('dataSourceTile'),
                title: s.dataModeLabel,
                subtitle: _app.mode == DataMode.mock
                    ? 'Mock (локальные демо-данные)'
                    : 'API: ${_app.baseUrl}',
                leading: Icon(
                  _app.mode == DataMode.mock
                      ? Icons.science_outlined
                      : Icons.cloud_done_outlined,
                  color: context.accent,
                ),
                onTap: widget.onDataSource,
              ),
              const SizedBox(height: 16),
              LiniyaButton.secondary(
                key: const Key('logoutButton'),
                label: s.logout,
                icon: Icons.logout_rounded,
                expanded: true,
                onPressed: () =>
                    _open((_) => TeacherLogoutScreen(appState: _app)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _hero(AppStrings s, MobileSession sess, String name) {
    return Row(
      children: [
        ProfileAvatar(
          profile: _app.profile,
          fallbackName: name,
          radius: 36,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  key: const Key('profileName'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: context.ink)),
              Text(sess.phone,
                  style: TextStyle(fontSize: 13, color: context.inkSubtle)),
              Text('${sess.tenantName} · ${s.roleName(sess.role)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: context.successFg)),
            ],
          ),
        ),
        LiniyaHeaderButton(
          key: const Key('profileEditButton'),
          icon: Icons.edit_outlined,
          semanticLabel: s.profileEditTooltip,
          onPressed: () => _open((_) => ProfileEditScreen(appState: _app)),
        ),
      ],
    );
  }

  Widget _incomeCard(AppStrings s, DateTime now) {
    final accrued = _accruedThisMonth;
    final f = _forecast;
    final estimate = f?.estimatedTotalDirams ?? 0;
    final progress = estimate > 0 ? accrued / estimate : 0.0;
    return LiniyaCard(
      key: const Key('profileIncomeCard'),
      radius: 24,
      color: context.successBg.withValues(alpha: 0.45),
      borderColor: context.accent.withValues(alpha: 0.25),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const Key('incomeTile'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => _open((_) => SalaryIncomeScreen(appState: _app)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.incomeCardTitle(now.month),
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: context.successFg)),
                Text(statementMoney(s, accrued),
                    key: const Key('profileIncomeAmount'),
                    style: TextStyle(
                        fontSize: 32,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: context.successFg,
                        fontFeatures: LiniyaType.tabular)),
                Text(s.incomePaidAtMonthEnd,
                    style: TextStyle(fontSize: 13, color: context.inkSubtle)),
                if (f != null && estimate > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    s.incomeForecastLine(
                        statementMoney(s, estimate), f.conductedLessons),
                    key: const Key('profileIncomeForecast'),
                    style: TextStyle(fontSize: 13, color: context.inkSubtle),
                  ),
                  const SizedBox(height: 8),
                  LiniyaProgressBar(value: progress, height: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: LiniyaButton.secondary(
                  key: const Key('openStatement'),
                  label: s.statementButton,
                  expanded: true,
                  onPressed: () =>
                      _open((_) => SalaryIncomeScreen(appState: _app)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LiniyaButton.secondary(
                  key: const Key('openPayoutHistory'),
                  label: s.salaryHistoryTitle,
                  expanded: true,
                  onPressed: () =>
                      _open((_) => SalaryPayoutsScreen(appState: _app)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _languageThemeCard(AppStrings s) {
    return LiniyaCard(
      key: const Key('languageThemeCard'),
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.languageLabel,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.inkSubtle)),
          const SizedBox(height: 8),
          ProfileSegmented<AppLocale>(
            options: [for (final l in AppLocale.values) (l, l.label)],
            selected: _app.locale,
            onChanged: _app.setLocale,
          ),
          const SizedBox(height: 14),
          Text(s.themeLabel,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.inkSubtle)),
          const SizedBox(height: 8),
          ProfileSegmented<ThemeMode>(
            options: [
              (ThemeMode.system, s.themeSystem),
              (ThemeMode.light, s.themeLight),
              (ThemeMode.dark, s.themeDark),
            ],
            selected: _app.themeMode,
            onChanged: _app.setThemeMode,
          ),
        ],
      ),
    );
  }
}
