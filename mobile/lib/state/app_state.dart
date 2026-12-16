import 'dart:async';

import 'package:flutter/material.dart';

import '../core/error/api_error.dart';
import '../core/error/error_formatter.dart';
import '../core/net/network_error.dart';
import '../core/outbox/outbox.dart';
import '../core/grading/quiz_models.dart';
import '../core/notifications/teacher_notification_prefs.dart';
import '../core/storage/app_preferences.dart';
import '../data/models/auth_models.dart';
import '../data/models/course_models.dart';
import '../data/models/journal_models.dart';
import '../data/models/material_content_models.dart';
import '../data/models/material_models.dart';
import '../data/models/profile_models.dart';
import '../data/models/role_models.dart';
import '../data/models/salary_models.dart';
import '../data/models/salary_statement_models.dart';
import '../data/models/teacher_chat_models.dart';
import '../data/repositories/edu_repository.dart';
import '../data/repositories/http_edu_repository.dart';
import '../data/repositories/mock_edu_repository.dart';
import '../l10n/app_strings.dart';
import 'materials_service.dart';
import 'payments_service.dart';
import 'teaching_overview.dart';

enum DataMode { mock, api }

/// Итог сохранения отметок: либо ответ сервера, либо операция поставлена в очередь (нет сети).
class AttendanceSaveResult {
  const AttendanceSaveResult({this.detail, this.queued = false});

  final LessonDetail? detail;
  final bool queued;
}

/// Итог начисления баллов: остаток бюджета либо постановка в очередь (нет сети).
class GrantPointsResult {
  const GrantPointsResult({this.remaining, this.queued = false});

  final int? remaining;
  final bool queued;
}

/// Единое состояние приложения «Линия» (авторизация, тема, персистентность, выбор роли,
/// смена, расписание, тесты, зарплата, каталог центров, контуры Ученик / Родитель).
class AppState extends ChangeNotifier {
  AppState({
    EduRepository? initialRepository,
    DataMode initialMode = DataMode.mock,
    String initialBaseUrl = 'http://localhost:8080',
    AppPreferences? preferences,
    Outbox? outbox,
  })  : _mode = initialMode,
        _baseUrl = initialBaseUrl,
        _prefs = preferences ?? AppPreferences(),
        _outbox = outbox ?? Outbox() {
    _repo = initialRepository ??
        (initialMode == DataMode.mock
            ? MockEduRepository()
            : _newHttpRepository(initialBaseUrl));
    _outbox.addListener(notifyListeners);
    teaching = TeachingOverviewService(
      repo: () => _repo,
      token: () => _token,
      teacherId: () => _teacherId,
      memberships: () => _session?.memberships ?? const [],
    );
    materials = MaterialsService(
      repo: () => _repo,
      token: () => _token,
      centerId: () => _centerId,
    );
    payments = PaymentsService(
      repo: () => _repo,
      token: () => _token,
      centerId: () => _centerId,
      role: () => _session?.role ?? 'parent',
      isMock: () => _mode == DataMode.mock,
    )..afterPayment = () => _session?.role == 'student'
        ? refreshStudentWorkspace()
        : refreshParentWorkspace();
  }

  /// «Материалы» текущего центра: темы, материалы, задания, тесты.
  late final MaterialsService materials;

  /// Начисления по месяцам, платежи, квитанции и сверка платежей центра.
  late final PaymentsService payments;

  /// Кросс-центровые данные преподавателя с кешем (центры, группы, история зарплаты, прогноз).
  late final TeachingOverviewService teaching;

  final AppPreferences _prefs;
  final Outbox _outbox;

  HttpEduRepository _newHttpRepository(String baseUrl) =>
      HttpEduRepository(baseUrl: baseUrl, localeProvider: () => _locale.code);

  AppLocale _locale = AppLocale.ru;
  ThemeMode _themeMode = ThemeMode.system;
  DataMode _mode;
  String _baseUrl;
  late EduRepository _repo;

  // Сессия и выбор членства (BR-035, BR-040)
  MobileSession? _session;
  String? _pendingSelectToken;
  List<Membership> _pendingMemberships = const [];

  // Переключение роли/центра из уже открытой сессии: прежняя сессия для возврата
  // по «Назад» и фильтр показываемых членств (например, только teacher).
  MobileSession? _previousSession;
  String? _switchRoleFilter;

  // Локальный редактируемый профиль (аватар, контактная информация).
  UserProfile _profile = UserProfile.empty;

  // Способ получения зарплаты преподавателем (локально, задаёт сам преподаватель).
  TeacherPayoutMethod _payoutMethod = const TeacherPayoutMethod();

  // Рабочее состояние преподавателя
  bool _isLoadingTeacherData = false;
  String? _teacherDataError;
  List<BranchPoint> _branches = const [];
  List<TeacherGroup> _groups = const [];
  List<LessonSlot> _slots = const [];
  List<TeacherTest> _tests = const [];
  List<SalaryScheme> _schemes = const [];
  List<SalaryAccrual> _accruals = const [];

  // Уведомления, приглашения, каталог, NPS и контуры Ученик / Родитель
  List<AppNotification> _notifications = const [];
  List<StaffInvitation> _staffInvitations = const [];
  bool _isLoadingRoleData = false;
  String? _roleDataError;
  StudentDashboard? _studentDashboard;
  List<LessonMaterial> _studentMaterials = const [];
  List<Topic> _studentTopics = const [];
  List<ScheduleEventItem> _studentSchedule = const [];
  List<PointHistoryItem> _studentPointHistory = const [];
  List<RewardItem> _rewards = const [];
  List<AchievementBadge> _studentBadges = const [];
  Set<int> _doneHomeworkIds = {};
  Set<int> _readMaterialIds = {};
  final Map<int, TestAttemptResult> _completedTestResults = {};
  int _studentBonusXp = 0;
  final Set<int> _rewardedHomeworkIds = {};
  final Set<int> _rewardedScheduleHwIds = {};
  final Set<int> _rewardedTestIds = {};

  List<ParentChildSummary> _parentChildren = const [];
  List<ParentInvoice> _parentInvoices = const [];
  List<PaymentReceipt> _parentReceipts = const [];
  Map<int, List<AttendanceRecordItem>> _childAttendanceByChild = {};
  Map<int, List<ScheduleEventItem>> _childScheduleByChild = {};

  List<CatalogBranch> _catalogBranches = const [];
  List<TrialLead> _trialLeads = const [];
  List<LessonNpsPending> _pendingNps = const [];

  List<ClassStoryPost> _classStories = const [];
  List<HomeworkItem> _homeworks = const [];
  CenterDashboardSummary? _centerDashboard;
  List<CenterIncident> _centerIncidents = const [];
  List<CenterChatMessage> _centerChats = const [];

  AppLocale get locale => _locale;
  AppStrings get strings => AppStrings(_locale);
  ThemeMode get themeMode => _themeMode;
  DataMode get mode => _mode;
  String get baseUrl => _baseUrl;
  EduRepository get repo => _repo;

  MobileSession? get session => _session;
  String? get pendingSelectToken => _pendingSelectToken;

  /// Членства для экрана выбора. При переключении роли из кабинета применяется
  /// фильтр (`_switchRoleFilter`), чтобы препод видел только teacher-членства (#1).
  List<Membership> get pendingMemberships {
    final filter = _switchRoleFilter;
    if (filter == null) return _pendingMemberships;
    return _pendingMemberships.where((m) => m.role == filter).toList();
  }

  /// Группирует переданный список членств так, чтобы каждая роль (`teacher`, `center_admin`,
  /// `parent`, `student`, `cashier` и т.д.) встречалась ровно один раз.
  /// Для текущей роли предпочитается активный центр сессии.
  List<Membership> deduplicateMembershipsByRole(
    List<Membership> source, {
    int? preferredTenantId,
  }) {
    final byRole = <String, Membership>{};
    final activeTenant =
        preferredTenantId ?? _session?.tenantId ?? _previousSession?.tenantId;
    for (final m in source) {
      final existing = byRole[m.role];
      if (existing == null) {
        byRole[m.role] = m;
      } else if (activeTenant != null &&
          m.tenantId == activeTenant &&
          existing.tenantId != activeTenant) {
        byRole[m.role] = m;
      }
    }
    return byRole.values.toList();
  }

  /// Уникальные роли текущей сессии (ровно одна запись «Преподаватель», даже если центров несколько).
  List<Membership> get uniqueRoleMemberships =>
      deduplicateMembershipsByRole(_session?.memberships ?? const []);

  /// Уникальные роли для корневого экрана выбора роли после входа / при переключении.
  List<Membership> get uniquePendingRoleMemberships =>
      deduplicateMembershipsByRole(pendingMemberships);

  /// Все учебные центры пользователя для указанной роли (например, все центры где он `teacher`).
  List<Membership> centersForRole(String role, {List<Membership>? source}) {
    final list = source ??
        (_session?.memberships.isNotEmpty == true
            ? _session!.memberships
            : _pendingMemberships);
    final seen = <int>{};
    return [
      for (final m in list)
        if (m.role == role && seen.add(m.tenantId)) m,
    ];
  }

  bool get isAuthenticated => _session != null;

  /// Идёт переключение из открытой сессии (есть куда вернуться по «Назад»),
  /// в отличие от первичного выбора членства после входа.
  bool get isSwitchingMembership => _previousSession != null;

  /// Сессия, из которой начато переключение (центр и роль для пометки «текущий»).
  MobileSession? get previousSession => _previousSession;

  /// Локальный профиль текущего аккаунта (пустой, пока не задан).
  UserProfile get profile => _profile;

  /// Имя для отображения: заданное в профиле переопределяет имя из сессии.
  String get effectiveName {
    if (_profile.displayName.trim().isNotEmpty) return _profile.displayName.trim();
    return _session?.name ?? '';
  }

  /// Можно ли редактировать профиль: только в mock-режиме (серверного эндпоинта нет).
  bool get canEditProfile => _mode == DataMode.mock;

  /// Способ получения зарплаты (куда центр начисляет).
  TeacherPayoutMethod get payoutMethod => _payoutMethod;
  bool get needsMembershipSelection =>
      _session == null && _pendingSelectToken != null;

  bool get isLoadingTeacherData => _isLoadingTeacherData;
  String? get teacherDataError => _teacherDataError;
  List<BranchPoint> get branches => _branches;
  List<TeacherGroup> get groups => _groups;
  List<LessonSlot> get slots => _slots;
  List<TeacherTest> get tests => _tests;
  List<SalaryScheme> get schemes => _schemes;
  List<SalaryAccrual> get accruals => _accruals;

  List<AppNotification> get notifications => _notifications;
  int get unreadNotificationsCount =>
      _notifications.where((n) => !n.read).length;
  List<StaffInvitation> get staffInvitations => _staffInvitations;
  /// Приглашения, на которые ещё можно ответить (срок не вышел, не отозваны).
  int get pendingStaffInvitationsCount {
    final now = DateTime.now();
    return _staffInvitations.where((i) => i.isActionableAt(now)).length;
  }
  bool get isLoadingRoleData => _isLoadingRoleData;
  String? get roleDataError => _roleDataError;
  StudentDashboard? get studentDashboard => _studentDashboard;
  List<LessonMaterial> get studentMaterials => _studentMaterials;
  List<Topic> get studentTopics => _studentTopics;
  List<ScheduleEventItem> get studentSchedule => _studentSchedule;
  List<PointHistoryItem> get studentPointHistory => _studentPointHistory;
  List<RewardItem> get rewards => _rewards;
  List<AchievementBadge> get studentBadges => _studentBadges;
  Set<int> get doneHomeworkIds => Set<int>.unmodifiable(_doneHomeworkIds);
  Set<int> get readMaterialIds => Set<int>.unmodifiable(_readMaterialIds);
  TestAttemptResult? testResultFor(int testId) => _completedTestResults[testId];

  int get effectiveStudentXp =>
      (_studentDashboard?.xp ?? 0) + _studentBonusXp;

  List<ParentChildSummary> get parentChildren => _parentChildren;
  List<ParentInvoice> get parentInvoices => _parentInvoices;
  List<PaymentReceipt> get parentReceipts => _parentReceipts;
  List<AttendanceRecordItem> attendanceForChild(int childId) =>
      _childAttendanceByChild[childId] ?? const [];
  List<ScheduleEventItem> scheduleForChild(int childId) =>
      _childScheduleByChild[childId] ?? const [];

  List<CatalogBranch> get catalogBranches => _catalogBranches;
  List<TrialLead> get trialLeads => _trialLeads;
  List<LessonNpsPending> get pendingNps => _pendingNps;

  List<ClassStoryPost> get classStories => _classStories;
  List<HomeworkItem> get homeworks => _homeworks;
  CenterDashboardSummary? get centerDashboard => _centerDashboard;
  List<CenterIncident> get centerIncidents => _centerIncidents;
  List<CenterChatMessage> get centerChats => _centerChats;

  /// Восстанавливает локальные настройки, отметки и сохранённую сессию при запуске.
  Future<void> restore() async {
    final savedLocale = await _prefs.loadLocale();
    if (savedLocale != null) {
      _locale = savedLocale;
    }
    final savedTheme = await _prefs.loadThemeMode();
    if (savedTheme != null) {
      _themeMode = savedTheme;
    }
    final cfg = await _prefs.loadDataConfig();
    if (cfg.baseUrl != null && cfg.baseUrl!.isNotEmpty) {
      _baseUrl = cfg.baseUrl!;
    }
    if (cfg.mode != null && cfg.mode != _mode) {
      _mode = cfg.mode!;
      if (_repo is HttpEduRepository) {
        (_repo as HttpEduRepository).close();
      }
      _repo = _mode == DataMode.mock
          ? MockEduRepository()
          : _newHttpRepository(_baseUrl);
    }

    await _outbox.load();
    _doneHomeworkIds = await _prefs.loadDoneHomeworkIds();
    _readMaterialIds = await _prefs.loadReadMaterialIds();

    if (_session == null && _pendingSelectToken == null) {
      final savedSession = await _prefs.loadSession();
      if (savedSession != null) {
        await _activateSession(savedSession);
        return;
      }
    }
    notifyListeners();
  }

  /// Подмена сессии в тестах без прохода через вход.
  @visibleForTesting
  void debugSetSession(MobileSession session) => _session = session;

  void setLocale(AppLocale next) {
    if (_locale == next) return;
    _locale = next;
    _prefs.saveLocale(next);
    notifyListeners();
  }

  void toggleLocale() {
    final next = switch (_locale) {
      AppLocale.ru => AppLocale.tg,
      AppLocale.tg => AppLocale.en,
      AppLocale.en => AppLocale.ru,
    };
    setLocale(next);
  }

  void setThemeMode(ThemeMode next) {
    if (_themeMode == next) return;
    _themeMode = next;
    _prefs.saveThemeMode(next);
    notifyListeners();
  }

  void configureDataSource(DataMode nextMode, {String? baseUrl}) {
    final nextUrl = (baseUrl ?? _baseUrl).trim();
    _mode = nextMode;
    if (nextUrl.isNotEmpty) {
      _baseUrl = nextUrl;
    }
    if (_repo is HttpEduRepository) {
      (_repo as HttpEduRepository).close();
    }
    _repo = _mode == DataMode.mock
        ? MockEduRepository()
        : _newHttpRepository(_baseUrl);
    _prefs.saveDataConfig(_mode, _baseUrl);
    teaching.clear();
    logout();
  }

  // --- Авторизация и безопасность (SYS-ACC-010, SYS-ACC-030) ---

  Future<void> requestOtp(String phone) async {
    await _repo.requestOtp(phone, locale: _locale.code);
  }

  Future<void> verifyOtp(String phone, String code) async {
    final res = await _repo.verifyOtp(phone, code, locale: _locale.code);
    if (res.session != null) {
      await _activateSession(res.session!);
      return;
    }
    _pendingSelectToken = res.selectToken;
    _pendingMemberships = res.memberships;
    notifyListeners();
  }

  Future<void> selectMembership(Membership m) async {
    final token = _pendingSelectToken ?? _session?.token;
    if (token == null) return;
    final sess = await _repo.selectMembership(
      selectToken: token,
      tenantId: m.tenantId,
      role: m.role,
      locale: _locale.code,
    );
    final enriched = sess.memberships.isEmpty && _pendingMemberships.isNotEmpty
        ? sess.copyWith(memberships: _pendingMemberships)
        : sess;
    await _activateSession(enriched);
  }

  Future<void> loginWithPassword(String login, String password) async {
    final sess = await _repo.loginWithPassword(
      login,
      password,
      locale: _locale.code,
    );
    await _activateSession(sess);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _repo.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
      token: _token,
      locale: _locale.code,
    );
    if (_session != null && _session!.mustChangePassword) {
      _session = _session!.copyWith(mustChangePassword: false);
      await _prefs.saveSession(_session);
      notifyListeners();
    }
  }

  /// Сохраняет локальный профиль текущего аккаунта. Доступно только в mock-режиме:
  /// серверного эндпоинта профиля нет.
  Future<void> updateProfile(UserProfile next) async {
    final sess = _session;
    if (sess == null) return;
    _profile = next;
    await _prefs.saveProfile(sess.accountId, next);
    notifyListeners();
  }

  /// Сохраняет способ выплаты зарплаты (локально, по аккаунту).
  Future<void> setPayoutMethod(TeacherPayoutMethod method) async {
    final sess = _session;
    if (sess == null) return;
    _payoutMethod = method;
    await _prefs.savePayoutMethod(sess.accountId, method);
    notifyListeners();
  }

  Future<List<SalaryPayout>> listTeacherPayouts({int? centerId}) {
    return _repo.listTeacherPayouts(
      centerId: centerId ?? _centerId,
      teacherId: _teacherId,
      token: _token,
    );
  }

  static String _isoDay(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Начисления за календарный месяц (для ведомости): текущего центра или
  /// [centerId], если он задан (фильтр «Центр» во вкладке «Доходы»).
  Future<List<SalaryAccrual>> listSalaryAccrualsForMonth(int year, int month,
      {int? centerId}) {
    return _repo.listSalaryAccruals(
      centerId: centerId ?? _centerId,
      teacherId: _teacherId,
      fromDate: _isoDay(DateTime(year, month, 1)),
      toDate: _isoDay(DateTime(year, month + 1, 0)),
      token: _token,
    );
  }

  /// Ручные записи центра (премии, авансы, штрафы) за месяц: текущего центра
  /// или [centerId], если он задан. В режиме API — `ApiException.notAvailable`.
  Future<List<SalaryAdjustment>> listSalaryAdjustments(int year, int month,
      {int? centerId}) {
    return _repo.listSalaryAdjustments(
      centerId: centerId ?? _centerId,
      teacherId: _teacherId,
      year: year,
      month: month,
      token: _token,
    );
  }

  /// Настройки уведомлений преподавателя (локально, по аккаунту).
  Future<TeacherNotificationPrefs> loadTeacherNotificationPrefs() async {
    final sess = _session;
    if (sess == null) return const TeacherNotificationPrefs();
    return _prefs.loadTeacherNotificationPrefs(sess.accountId);
  }

  Future<void> saveTeacherNotificationPrefs(
      TeacherNotificationPrefs prefs) async {
    final sess = _session;
    if (sess == null) return;
    await _prefs.saveTeacherNotificationPrefs(sess.accountId, prefs);
  }

  /// Демо-выплата центром за период текущим способом преподавателя.
  Future<SalaryPayout> emulateTeacherPayout({
    required String periodLabel,
    required int amountDirams,
  }) {
    return _repo.emulateTeacherPayout(
      centerId: _centerId,
      teacherId: _teacherId,
      periodLabel: periodLabel,
      amountDirams: amountDirams,
      channel: _payoutMethod.channel,
      requisites: _payoutMethod.requisites,
      token: _token,
    );
  }

  Future<List<UserDeviceSession>> listActiveSessions() {
    return _repo.listActiveSessions(token: _token);
  }

  Future<void> revokeOtherSessions() {
    return _repo.revokeOtherSessions(token: _token);
  }

  /// Загружает список приглашений пользователя в сотрудники центров.
  Future<List<StaffInvitation>> loadStaffInvitations() async {
    final token = _pendingSelectToken ?? _session?.token ?? '';
    final list = await _repo.listStaffInvitations(token: token);
    _staffInvitations = list;
    notifyListeners();
    return list;
  }

  /// Принимает или отклоняет заявку на добавление в сотрудники центра.
  /// При принятии синхронизирует список членств текущей сессии.
  Future<StaffInvitation> respondStaffInvitation(
    int invitationId, {
    required bool accept,
  }) async {
    final token = _pendingSelectToken ?? _session?.token ?? '';
    final updated = await _repo.respondStaffInvitation(
      invitationId: invitationId,
      accept: accept,
      token: token,
    );
    _staffInvitations = [
      for (final item in _staffInvitations)
        if (item.id == invitationId) updated else item,
    ];
    if (accept) {
      final latestMemberships = await _repo.loadMyMemberships(
        token: token,
        locale: _locale.code,
      );
      if (_session != null) {
        _session = _session!.copyWith(memberships: latestMemberships);
        await _prefs.saveSession(_session);
      }
      if (_pendingMemberships.isNotEmpty) {
        _pendingMemberships = latestMemberships;
      }
      teaching.clear();
    }
    notifyListeners();
    return updated;
  }

  /// Переключает активный учебный центр преподавателя на лету без сброса навигации вкладок.
  Future<void> switchTeacherCenter(int tenantId) async {
    final sess = _session;
    if (sess == null || sess.role != 'teacher' || sess.tenantId == tenantId) {
      return;
    }
    final target = sess.memberships.where(
      (m) => m.role == 'teacher' && m.tenantId == tenantId,
    );
    if (target.isEmpty) return;
    final m = target.first;
    final next = await _repo.selectMembership(
      selectToken: sess.token,
      tenantId: m.tenantId,
      role: 'teacher',
      locale: _locale.code,
    );
    _session = next.memberships.isEmpty
        ? next.copyWith(memberships: sess.memberships)
        : next;
    await _prefs.saveSession(_session);
    await refreshTeacherWorkspace();
  }

  /// Открывает экран переключения центра/роли без повторного ввода телефона (NFR-CLI-020).
  /// [roleFilter] — показывать только членства этой роли (например, `teacher`, #1).
  void beginMembershipSwitch({String? roleFilter}) {
    final current = _session;
    if (current == null) return;
    _previousSession = current;
    _switchRoleFilter = roleFilter;
    _pendingSelectToken = current.token;
    _pendingMemberships = current.memberships;
    _session = null;
    notifyListeners();
  }

  /// Отмена переключения: возврат в прежнюю сессию без повторного входа (#12).
  void cancelMembershipSwitch() {
    final prev = _previousSession;
    if (prev == null) {
      cancelMembershipSelection();
      return;
    }
    _session = prev;
    _previousSession = null;
    _switchRoleFilter = null;
    _pendingSelectToken = null;
    _pendingMemberships = const [];
    notifyListeners();
  }

  void cancelMembershipSelection() {
    _previousSession = null;
    _switchRoleFilter = null;
    _pendingSelectToken = null;
    _pendingMemberships = const [];
    notifyListeners();
  }

  void logout() {
    teaching.clear();
    _session = null;
    _previousSession = null;
    _switchRoleFilter = null;
    _pendingSelectToken = null;
    _pendingMemberships = const [];
    _profile = UserProfile.empty;
    _payoutMethod = const TeacherPayoutMethod();
    _branches = const [];
    _groups = const [];
    _slots = const [];
    _tests = const [];
    _schemes = const [];
    _accruals = const [];
    _notifications = const [];
    _staffInvitations = const [];
    _studentDashboard = null;
    _studentMaterials = const [];
    _studentTopics = const [];
    _studentSchedule = const [];
    _studentPointHistory = const [];
    _rewards = const [];
    _studentBadges = const [];
    _completedTestResults.clear();
    _studentBonusXp = 0;
    _rewardedHomeworkIds.clear();
    _rewardedScheduleHwIds.clear();
    _rewardedTestIds.clear();
    _parentChildren = const [];
    _parentInvoices = const [];
    _parentReceipts = const [];
    _childAttendanceByChild = {};
    _childScheduleByChild = {};
    _pendingNps = const [];
    _classStories = const [];
    _homeworks = const [];
    _centerDashboard = null;
    _centerIncidents = const [];
    _centerChats = const [];
    _teacherDataError = null;
    _roleDataError = null;
    _prefs.saveSession(null);
    notifyListeners();
  }

  Future<void> _activateSession(MobileSession sess) async {
    teaching.clear();
    _session = sess;
    _previousSession = null;
    _switchRoleFilter = null;
    _pendingSelectToken = null;
    _pendingMemberships = const [];
    _profile = await _prefs.loadProfile(sess.accountId) ?? UserProfile.empty;
    _payoutMethod = await _prefs.loadPayoutMethod(sess.accountId) ??
        const TeacherPayoutMethod();
    if (sess.role == 'student') {
      _studentBonusXp = await _prefs.loadStudentBonusXp(sess.accountId);
    } else {
      _studentBonusXp = 0;
    }
    await _prefs.saveSession(sess);
    try {
      _staffInvitations = await _repo.listStaffInvitations(token: sess.token);
    } catch (_) {
      _staffInvitations = const [];
    }
    notifyListeners();
    unawaited(_flushOutboxAfterLogin());

    if (sess.role == 'teacher') {
      await refreshTeacherWorkspace();
    } else if (sess.role == 'student') {
      await refreshStudentWorkspace();
    } else if (sess.role == 'parent') {
      await refreshParentWorkspace();
    } else if (sess.role == 'center_admin' || sess.role == 'owner') {
      await refreshAdminWorkspace();
    }
  }

  // --- Контур преподавателя ---

  int get _centerId => _session?.tenantId ?? 0;
  int get _teacherId => _session?.teacherId ?? _session?.accountId ?? 1;
  String get _token => _session?.token ?? '';

  Future<void> refreshTeacherWorkspace() async {
    final sess = _session;
    if (sess == null || sess.role != 'teacher') return;

    _isLoadingTeacherData = true;
    _teacherDataError = null;
    // Явное обновление (pull-to-refresh, после проведения занятия): кросс-центровой кеш тоже сбрасываем.
    teaching.clear();
    _historyCache.clear();
    notifyListeners();

    try {
      final now = DateTime.now();
      final fromDate = _fmtDate(now.subtract(const Duration(days: 1)));
      final toDate = _fmtDate(now.add(const Duration(days: 6)));

      final results = await Future.wait([
        _repo.listBranches(_centerId, token: _token),
        _repo.listTeacherGroups(_centerId, _teacherId, token: _token),
        _repo.listScheduleSlots(
          centerId: _centerId,
          teacherId: _teacherId,
          fromDate: fromDate,
          toDate: toDate,
          token: _token,
        ),
        _repo.listTests(_centerId, token: _token),
        _repo.listSalarySchemes(
          centerId: _centerId,
          teacherId: _teacherId,
          token: _token,
        ),
        _repo.listSalaryAccruals(
          centerId: _centerId,
          teacherId: _teacherId,
          token: _token,
        ),
        _repo.listNotifications(
          centerId: _centerId,
          role: 'teacher',
          token: _token,
        ),
        _repo.listClassStories(centerId: _centerId, token: _token),
        _repo.listHomeworks(centerId: _centerId, token: _token),
        _repo.listStaffInvitations(token: _token),
      ]);

      _branches = results[0] as List<BranchPoint>;
      _groups = results[1] as List<TeacherGroup>;
      _slots = results[2] as List<LessonSlot>;
      _tests = results[3] as List<TeacherTest>;
      _schemes = results[4] as List<SalaryScheme>;
      _accruals = results[5] as List<SalaryAccrual>;
      _notifications = results[6] as List<AppNotification>;
      _classStories = results[7] as List<ClassStoryPost>;
      _homeworks = results[8] as List<HomeworkItem>;
      _staffInvitations = results[9] as List<StaffInvitation>;
    } catch (e) {
      _teacherDataError = formatUserError(e, strings);
    } finally {
      _isLoadingTeacherData = false;
      notifyListeners();
    }
  }

  Future<LessonDetail> openOrLoadLesson(LessonSlot slot) async {
    final lessonId = slot.lessonId ??
        (await _repo.openLesson(
          centerId: _centerId,
          groupId: slot.groupId,
          date: slot.date,
          teacherId: _teacherId,
          adHoc: slot.adHoc,
          token: _token,
        ))
            .id;

    final detail = await _repo.getLesson(
      centerId: _centerId,
      lessonId: lessonId,
      token: _token,
    );
    await _reloadScheduleOnly();
    return detail;
  }

  /// Группа, на которой нужно открыть вкладку «Материалы» (переход из карточки группы).
  /// Экран «Материалов» забирает значение один раз и сбрасывает его.
  int? _materialsFocusGroupId;

  void focusMaterialsOnGroup(int groupId) {
    _materialsFocusGroupId = groupId;
    notifyListeners();
  }

  int? takeMaterialsFocusGroup() {
    final id = _materialsFocusGroupId;
    _materialsFocusGroupId = null;
    return id;
  }

  /// Прикрепляет ([courseId] задан) или открепляет курс группы (BR-042) и обновляет список групп.
  Future<TeacherGroup> setGroupCourse({
    required int groupId,
    int? courseId,
    bool copyHomework = false,
  }) async {
    final updated = await _repo.setGroupCourse(
      centerId: _centerId,
      groupId: groupId,
      courseId: courseId,
      copyHomework: copyHomework,
      token: _token,
    );
    _groups =
        await _repo.listTeacherGroups(_centerId, _teacherId, token: _token);
    teaching.invalidateGroups(_centerId);
    notifyListeners();
    return updated;
  }

  /// Загружает занятие по идентификатору (переход из уведомления).
  Future<LessonDetail> loadLessonDetail(int lessonId) {
    return _repo.getLesson(
      centerId: _centerId,
      lessonId: lessonId,
      token: _token,
    );
  }

  Future<LessonDetail> openAdHocLesson(int groupId, String date) async {
    final lesson = await _repo.openLesson(
      centerId: _centerId,
      groupId: groupId,
      date: date,
      teacherId: _teacherId,
      adHoc: true,
      token: _token,
    );
    final detail = await _repo.getLesson(
      centerId: _centerId,
      lessonId: lesson.id,
      token: _token,
    );
    await _reloadScheduleOnly();
    return detail;
  }

  Future<AttendanceSaveResult> saveAttendance(
    int lessonId,
    List<AttendanceEntry> entries,
  ) async {
    // Один ключ на логическую операцию: повтор из очереди уходит с тем же Idempotency-Key.
    final key = generateUuid();
    try {
      final updated = await _repo.setAttendance(
        centerId: _centerId,
        lessonId: lessonId,
        entries: entries,
        token: _token,
        idempotencyKey: key,
      );
      await _prefs.clearJournalDraft(lessonId);
      _historyCache.clear();
      return AttendanceSaveResult(detail: updated);
    } catch (e) {
      final queued = isNetworkError(e) &&
          await _enqueue(OutboxKind.attendance, key, {
            'lessonId': lessonId,
            'entries': entries.map((x) => x.toJson()).toList(),
          });
      if (queued) return const AttendanceSaveResult(queued: true);
      rethrow;
    }
  }

  Future<void> saveJournalDraft(
    int lessonId,
    List<AttendanceEntry> entries,
  ) {
    return _prefs.saveJournalDraft(
      lessonId,
      entries.map((e) => e.toJson()).toList(),
    );
  }

  Future<List<Map<String, dynamic>>?> loadJournalDraft(int lessonId) {
    return _prefs.loadJournalDraft(lessonId);
  }

  Future<void> clearJournalDraft(int lessonId) {
    return _prefs.clearJournalDraft(lessonId);
  }

  /// Оценивает сумму зарплатного начисления по схеме группы до подтверждения проведения урока.
  int? estimateLessonSalaryDirams(int groupId, int presentCount) {
    final matches = _schemes.where((s) => s.groupId == groupId);
    if (matches.isEmpty) return null;
    final scheme = matches.first;
    if (scheme.type == 'fixed') return scheme.rateDirams;
    if (scheme.type == 'perhead') return scheme.rateDirams * presentCount;
    if (scheme.type == 'revshare') {
      return (scheme.lessonPriceDirams * presentCount * scheme.percent) ~/ 100;
    }
    return null;
  }

  Future<LessonDto> conductLesson(int lessonId) async {
    final res = await _repo.conductLesson(
      centerId: _centerId,
      lessonId: lessonId,
      token: _token,
    );
    await _prefs.clearJournalDraft(lessonId);
    await refreshTeacherWorkspace();
    return res;
  }

  /// Начинает урок (фиксирует время старта). Отметки открываются только после.
  Future<LessonDto> startLesson(int lessonId) async {
    final res = await _repo.startLesson(
      centerId: _centerId,
      lessonId: lessonId,
      token: _token,
    );
    // Вкладка «Сегодня» показывает «Урок идёт»: расписание берём заново.
    try {
      await _reloadScheduleOnly();
    } catch (_) {}
    return res;
  }

  Future<PointBudget> getPointBudget(int groupId) {
    return _repo.getPointBudget(
      centerId: _centerId,
      groupId: groupId,
      token: _token,
    );
  }

  Future<GrantPointsResult> grantPoints({
    required int groupId,
    required int studentId,
    required int amount,
    required String reason,
    int? lessonId,
  }) async {
    final key = generateUuid();
    try {
      final remaining = await _repo.grantPoints(
        centerId: _centerId,
        groupId: groupId,
        studentId: studentId,
        amount: amount,
        reason: reason,
        lessonId: lessonId,
        token: _token,
        idempotencyKey: key,
      );
      _groups =
          await _repo.listTeacherGroups(_centerId, _teacherId, token: _token);
      teaching.invalidateGroups(_centerId);
      notifyListeners();
      return GrantPointsResult(remaining: remaining);
    } catch (e) {
      // Сервер пока не дедуплицирует начисление по Idempotency-Key, поэтому при таймауте
      // (запрос мог дойти) не ставим в очередь: повтор рискует начислить баллы дважды.
      final safeToQueue = isNetworkError(e) && e is! TimeoutException;
      final queued = safeToQueue &&
          await _enqueue(OutboxKind.points, key, {
            'groupId': groupId,
            'studentId': studentId,
            'amount': amount,
            'reason': reason,
            if (lessonId != null) 'lessonId': lessonId,
          });
      if (queued) return const GrantPointsResult(queued: true);
      rethrow;
    }
  }

  /// Начисляет баллы сразу группе или выбранным ученикам с проверкой общего лимита группы (`N × X <= remaining`).
  Future<GrantPointsResult> grantPointsBatch({
    required int groupId,
    required List<int> studentIds,
    required int amountPerStudent,
    required String reason,
    int? lessonId,
  }) async {
    final remaining = await _repo.grantPointsBatch(
      centerId: _centerId,
      groupId: groupId,
      studentIds: studentIds,
      amountPerStudent: amountPerStudent,
      reason: reason,
      lessonId: lessonId,
      token: _token,
    );
    _groups =
        await _repo.listTeacherGroups(_centerId, _teacherId, token: _token);
    teaching.invalidateGroups(_centerId);
    notifyListeners();
    return GrantPointsResult(remaining: remaining);
  }

  // --- Курсы преподавателя, тесты с автопроверкой, ручная проверка ---
  // Тонкие обёртки над репозиторием: в mock-режиме работают, в API-режиме бросают
  // ApiException.notAvailable (экран показывает «в разработке на сервере»).

  Future<List<Course>> listMyCourses() =>
      _repo.listMyCourses(teacherId: _teacherId, token: _token);

  Future<List<Course>> listCenterCourses(int centerId) =>
      _repo.listCenterCourses(centerId: centerId, token: _token);

  Future<Course> createCourse({
    required String title,
    required String description,
    required String subject,
    required String level,
  }) =>
      _repo.createCourse(
        teacherId: _teacherId,
        authorName: _session?.name ?? '',
        title: title,
        description: description,
        subject: subject,
        level: level,
        token: _token,
      );

  Future<LessonMaterial> addCourseMaterial({
    required int courseId,
    required String title,
    required String kind,
    required String urlOrSize,
  }) =>
      _repo.addCourseMaterial(
        courseId: courseId,
        title: title,
        kind: kind,
        urlOrSize: urlOrSize,
        token: _token,
      );

  Future<CourseTest> createCourseTest({
    required int courseId,
    required String title,
    required GradingMode mode,
    required List<QuizQuestion> questions,
  }) =>
      _repo.createCourseTest(
        courseId: courseId,
        title: title,
        mode: mode,
        questions: questions,
        token: _token,
      );

  Future<CourseSection> addCourseSection({
    required int courseId,
    required String title,
  }) =>
      _repo.addCourseSection(courseId: courseId, title: title, token: _token);

  Future<CourseLesson> addCourseLesson({
    required int courseId,
    required String sectionId,
    required String title,
    String dur = '45 мин',
  }) =>
      _repo.addCourseLesson(
        courseId: courseId,
        sectionId: sectionId,
        title: title,
        dur: dur,
        token: _token,
      );

  Future<CourseLessonItem> addCourseLessonItem({
    required int courseId,
    required String sectionId,
    required String lessonId,
    required MaterialUiType uiType,
    required String title,
    String meta = '',
    int? quizId,
  }) =>
      _repo.addCourseLessonItem(
        courseId: courseId,
        sectionId: sectionId,
        lessonId: lessonId,
        uiType: uiType,
        title: title,
        meta: meta,
        quizId: quizId,
        token: _token,
      );

  Future<CourseTest> updateCourseTestMode({
    required int courseId,
    required int testId,
    required QuizSelectionMode selectionMode,
    int? questionCount,
  }) =>
      _repo.updateCourseTestMode(
        courseId: courseId,
        testId: testId,
        selectionMode: selectionMode,
        questionCount: questionCount,
        token: _token,
      );

  Future<Course> setCourseArchived({
    required int courseId,
    required bool archived,
  }) =>
      _repo.setCourseArchived(
        courseId: courseId,
        archived: archived,
        token: _token,
      );

  Future<Course> transferCourseToCenter(int courseId, int centerId) =>
      _repo.transferCourseToCenter(
          courseId: courseId, centerId: centerId, token: _token);

  Future<List<TeacherChatPreview>> listTeacherChats() =>
      _repo.listTeacherChats(teacherId: _teacherId, token: _token);

  /// Растёт после отправки сообщения и отметки прочтения: список чатов и бейдж
  /// вкладки перечитывают данные, даже если переписка открыта поверх другого экрана.
  final ValueNotifier<int> teacherChatsRevision = ValueNotifier<int>(0);

  Future<List<TeacherChatMessage>> listTeacherChatMessages(int chatId) =>
      _repo.listTeacherChatMessages(chatId: chatId, token: _token);

  /// Отправка с ключом идемпотентности: повтор с тем же ключом не дублирует сообщение.
  Future<TeacherChatMessage> sendTeacherChatMessage(
    int chatId,
    String text, {
    required String idempotencyKey,
  }) async {
    final msg = await _repo.sendTeacherChatMessage(
      chatId: chatId,
      text: text,
      idempotencyKey: idempotencyKey,
      token: _token,
    );
    teacherChatsRevision.value++;
    return msg;
  }

  Future<void> markTeacherChatRead(int chatId) async {
    await _repo.markTeacherChatRead(chatId: chatId, token: _token);
    teacherChatsRevision.value++;
  }

  Future<List<TeacherChatContact>> listTeacherChatContacts() =>
      _repo.listTeacherChatContacts(teacherId: _teacherId, token: _token);

  /// Кеш истории групп текущего центра: один запрос на группу, пока данные не
  /// сброшены (обновление кабинета, отметка занятия). Ключ — центр и группа.
  final Map<String, Future<List<LessonDetail>>> _historyCache = {};

  /// Проведённые занятия группы за последние [weeks] недель с отметками учеников
  /// (посещаемость и оценки для карточек группы и ученика). Использует
  /// существующие `listScheduleSlots` и `getLesson`; от старых к новым.
  /// Ошибка остаётся в кеше до [force] или сброса: экран показывает повтор.
  Future<List<LessonDetail>> loadGroupHistory(int groupId,
      {int weeks = 8, bool force = false}) {
    final key = '$_centerId|$groupId|$weeks';
    if (force) _historyCache.remove(key);
    return _historyCache.putIfAbsent(
        key, () => _fetchGroupHistory(groupId, weeks));
  }

  Future<List<LessonDetail>> _fetchGroupHistory(int groupId, int weeks) async {
    final now = DateTime.now();
    final slots = await _repo.listScheduleSlots(
      centerId: _centerId,
      teacherId: _teacherId,
      fromDate: _fmtDate(now.subtract(Duration(days: weeks * 7))),
      toDate: _fmtDate(now),
      token: _token,
    );
    final ids = <int>{
      for (final sl in slots)
        if (sl.groupId == groupId && sl.isConducted && sl.lessonId != null)
          sl.lessonId!,
    };
    final details = await Future.wait([
      for (final id in ids)
        _repo.getLesson(centerId: _centerId, lessonId: id, token: _token),
    ]);
    details.sort((a, b) {
      final byDate = a.lesson.date.compareTo(b.lesson.date);
      return byDate != 0 ? byDate : a.lesson.id.compareTo(b.lesson.id);
    });
    return details;
  }

  /// Сбрасывает кеш истории групп (после отметок занятия).
  void invalidateGroupHistory() => _historyCache.clear();

  Future<List<ReviewItem>> listPendingReviews() =>
      _repo.listPendingReviews(teacherId: _teacherId, token: _token);

  Future<ReviewItem> gradeManualAnswer({
    required int submissionId,
    required int questionIndex,
    required int points,
  }) async {
    final res = await _repo.gradeManualAnswer(
      submissionId: submissionId,
      questionIndex: questionIndex,
      points: points,
      token: _token,
    );
    return res;
  }

  // --- Очередь записей преподавателя (офлайн) ---

  bool _ownsOp(OutboxOp op) {
    final sess = _session;
    return sess != null &&
        op.accountId == sess.accountId &&
        op.centerId == sess.tenantId;
  }

  /// Число операций текущей сессии, ожидающих отправки.
  int get pendingOutboxCount => _outbox.pendingWhere(_ownsOp);

  Future<bool> _enqueue(
    OutboxKind kind,
    String key,
    Map<String, dynamic> payload,
  ) async {
    final sess = _session;
    if (sess == null || _mode != DataMode.api) return false;
    return _outbox.enqueue(OutboxOp(
      id: key,
      kind: kind,
      accountId: sess.accountId,
      centerId: sess.tenantId,
      payload: payload,
      createdAt: DateTime.now(),
    ));
  }

  /// Отправляет накопленные операции текущей сессии (при старте, после входа и вручную).
  Future<OutboxFlushResult?> flushOutbox() async {
    if (_session == null || _mode != DataMode.api) return null;
    return _outbox.flush(_ownsOp, _sendOutboxOp);
  }

  Future<void> _flushOutboxAfterLogin() async {
    final res = await flushOutbox();
    if (res != null && res.sent > 0 && _session?.role == 'teacher') {
      await refreshTeacherWorkspace();
    }
  }

  Future<void> _sendOutboxOp(OutboxOp op) async {
    switch (op.kind) {
      case OutboxKind.attendance:
        final lessonId = (op.payload['lessonId'] as num).toInt();
        final entries = (op.payload['entries'] as List)
            .whereType<Map>()
            .map((m) => AttendanceEntry.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        await _repo.setAttendance(
          centerId: op.centerId,
          lessonId: lessonId,
          entries: entries,
          token: _token,
          idempotencyKey: op.id,
        );
        await _prefs.clearJournalDraft(lessonId);
      case OutboxKind.points:
        final p = op.payload;
        await _repo.grantPoints(
          centerId: op.centerId,
          groupId: (p['groupId'] as num).toInt(),
          studentId: (p['studentId'] as num).toInt(),
          amount: (p['amount'] as num).toInt(),
          reason: (p['reason'] ?? '').toString(),
          lessonId: (p['lessonId'] as num?)?.toInt(),
          token: _token,
          idempotencyKey: op.id,
        );
    }
  }

  Future<List<LessonMaterial>> listMaterials(int groupId) {
    return _repo.listMaterials(
      centerId: _centerId,
      groupId: groupId,
      token: _token,
    );
  }

  Future<LessonMaterial> addMaterial({
    required int groupId,
    int? lessonId,
    required String title,
    required String kind,
    required String urlOrSize,
    String textContent = '',
    String attachmentName = '',
  }) {
    return _repo.addMaterial(
      centerId: _centerId,
      groupId: groupId,
      lessonId: lessonId,
      title: title,
      kind: kind,
      urlOrSize: urlOrSize,
      textContent: textContent,
      attachmentName: attachmentName,
      token: _token,
    );
  }

  Future<TeacherTest> createTest({
    int? groupId,
    int? lessonId,
    required String title,
    required List<TestQuestion> questions,
  }) async {
    final created = await _repo.createTest(
      centerId: _centerId,
      groupId: groupId,
      lessonId: lessonId,
      title: title,
      questions: questions,
      token: _token,
    );
    _tests = await _repo.listTests(_centerId, token: _token);
    notifyListeners();
    return created;
  }

  Future<LessonDto> updateLessonNotes({
    required int lessonId,
    required String topic,
    required String homework,
  }) {
    return _repo.updateLessonNotes(
      centerId: _centerId,
      lessonId: lessonId,
      topic: topic,
      homework: homework,
      token: _token,
    );
  }

  Future<List<PointTransaction>> listPointTransactions(int groupId) {
    return _repo.listPointTransactions(
      centerId: _centerId,
      groupId: groupId,
      token: _token,
    );
  }

  Future<TestAttemptResult> submitTestAttempt({
    required int testId,
    required List<int> answers,
  }) async {
    final res = await _repo.submitTestAttempt(
      centerId: _centerId,
      testId: testId,
      answers: answers,
      token: _token,
    );
    _completedTestResults[testId] = res;
    if (_session?.role == 'student') {
      final firstAttempt = _rewardedTestIds.add(testId);
      final xp = firstAttempt
          ? (res.scorePct >= 80 ? 25 : (res.scorePct >= 50 ? 15 : 10))
          : 5;
      if (_mode != DataMode.mock) {
        _awardStudentXp(xp);
      }
      await refreshStudentWorkspace();
    } else {
      notifyListeners();
    }
    return res;
  }

  // --- Уведомления (SYS-NTF-010) ---

  Future<void> markNotificationRead(int notificationId) async {
    _notifications = _notifications
        .map((n) => n.id == notificationId ? n.copyWith(read: true) : n)
        .toList();
    notifyListeners();
    final role = _session?.role ?? 'teacher';
    await _repo.markNotificationRead(
      centerId: _centerId,
      notificationId: notificationId,
      role: role,
      token: _token,
    );
  }

  Future<void> markAllNotificationsRead() async {
    _notifications =
        _notifications.map((n) => n.copyWith(read: true)).toList();
    notifyListeners();
    final role = _session?.role ?? 'teacher';
    await _repo.markAllNotificationsRead(
      centerId: _centerId,
      role: role,
      token: _token,
    );
  }

  // --- Каталог на карте и заявки (LRN-CAT-010, CTR-CRM-010) ---

  Future<void> loadCatalogBranches({String? direction, int? childAge}) async {
    _catalogBranches = await _repo.listCatalogBranches(
      direction: direction,
      childAge: childAge,
    );
    if (_token.isNotEmpty) {
      _trialLeads = await _repo.listTrialLeads(token: _token);
    }
    notifyListeners();
  }

  Future<TrialLead> submitTrialLead({
    required int branchId,
    required String childName,
    required int childAge,
    required String direction,
    required String preferredTime,
    required String phone,
  }) async {
    final lead = await _repo.submitTrialLead(
      branchId: branchId,
      childName: childName,
      childAge: childAge,
      direction: direction,
      preferredTime: preferredTime,
      phone: phone,
    );
    _trialLeads = await _repo.listTrialLeads(token: _token);
    notifyListeners();
    return lead;
  }

  Future<TrialLead> updateTrialLeadStatus({
    required int leadId,
    required String status,
  }) async {
    final updated = await _repo.updateTrialLeadStatus(
      centerId: _centerId,
      leadId: leadId,
      status: status,
      token: _token,
    );
    _trialLeads = _trialLeads
        .map((l) => l.id == leadId ? updated : l)
        .toList();
    notifyListeners();
    return updated;
  }

  // --- Контур Ученика (LRN-PRN-030, BR-036) ---

  Future<void> refreshStudentWorkspace() async {
    _isLoadingRoleData = true;
    _roleDataError = null;
    notifyListeners();
    try {
      final dash =
          await _repo.loadStudentDashboard(centerId: _centerId, token: _token);
      final tests = await _repo.listMyTests(centerId: _centerId, token: _token);
      final mats =
          await _repo.listMyMaterials(centerId: _centerId, token: _token);
      List<Topic> studentTopics = const [];
      try {
        studentTopics =
            await _repo.listMyTopics(centerId: _centerId, token: _token);
      } on ApiException catch (e) {
        if (!e.isNotAvailable) rethrow;
      }
      final results = await Future.wait([
        _repo.listNotifications(
          centerId: _centerId,
          role: 'student',
          token: _token,
        ),
        _repo.listStudentSchedule(centerId: _centerId, token: _token),
        _repo.listStudentPointHistory(centerId: _centerId, token: _token),
        _repo.listRewards(centerId: _centerId, token: _token),
        _repo.listStudentBadges(centerId: _centerId, token: _token),
        _repo.listPendingNps(
          centerId: _centerId,
          role: 'student',
          token: _token,
        ),
        _repo.listClassStories(
          centerId: _centerId,
          groupId: 10,
          token: _token,
        ),
        _repo.listHomeworks(
          centerId: _centerId,
          studentId: _session?.studentId ?? 101,
          token: _token,
        ),
      ]);

      final name = _session?.name ?? '';
      _studentDashboard = dash.studentName.isEmpty && name.isNotEmpty
          ? dash.copyWith(studentName: name)
          : dash;
      final accountId = _session?.accountId ?? 0;
      if (accountId > 0) {
        _studentBonusXp = await _prefs.loadStudentBonusXp(accountId);
      }
      _tests = tests;
      for (final t in tests) {
        final pct = t.myScorePct;
        if (pct == null) continue;
        _rewardedTestIds.add(t.id);
        _completedTestResults.putIfAbsent(
          t.id,
          () => TestAttemptResult(
            testId: t.id,
            totalQuestions: t.questions.length,
            correctAnswers: (pct * t.questions.length / 100).round(),
            scorePct: pct,
            earnedCoins: 0,
            submittedAt: t.mySubmittedAt ?? DateTime.now(),
          ),
        );
      }
      _studentTopics = studentTopics;
      _studentMaterials = mats;
      _notifications = results[0] as List<AppNotification>;
      _studentSchedule = results[1] as List<ScheduleEventItem>;
      _studentPointHistory = results[2] as List<PointHistoryItem>;
      _rewards = results[3] as List<RewardItem>;
      _studentBadges = results[4] as List<AchievementBadge>;
      _pendingNps = results[5] as List<LessonNpsPending>;
      _classStories = results[6] as List<ClassStoryPost>;
      _homeworks = results[7] as List<HomeworkItem>;
    } catch (e) {
      _roleDataError = formatUserError(e, strings);
    } finally {
      _isLoadingRoleData = false;
      notifyListeners();
    }
  }

  Future<MaterialDetail?> loadStudentMaterialDetail(int itemId) async {
    try {
      return await materials.detail(itemId);
    } on ApiException catch (e) {
      if (e.isNotAvailable) return null;
      rethrow;
    }
  }

  void toggleHomeworkDone(int scheduleId) {
    if (_doneHomeworkIds.contains(scheduleId)) {
      _doneHomeworkIds.remove(scheduleId);
    } else {
      _doneHomeworkIds.add(scheduleId);
      if (_session?.role == 'student' &&
          _rewardedScheduleHwIds.add(scheduleId)) {
        _awardStudentXp(5);
      }
    }
    _prefs.saveDoneHomeworkIds(_doneHomeworkIds);
    notifyListeners();
  }

  void markMaterialRead(int materialId) {
    if (_readMaterialIds.add(materialId)) {
      if (_session?.role == 'student') {
        _awardStudentXp(10);
      }
      _prefs.saveReadMaterialIds(_readMaterialIds);
      notifyListeners();
    }
  }

  void _awardStudentXp(int xp) {
    if (xp <= 0) return;
    _studentBonusXp += xp;
    final sess = _session;
    if (sess != null && sess.role == 'student' && sess.accountId > 0) {
      unawaited(_prefs.saveStudentBonusXp(sess.accountId, _studentBonusXp));
    }
  }

  Future<RewardItem> redeemReward(int rewardId) async {
    final item = await _repo.redeemReward(
      centerId: _centerId,
      rewardId: rewardId,
      token: _token,
    );
    await refreshStudentWorkspace();
    return item;
  }

  // --- Контур Родителя (LRN-PRN-010, LRN-PRN-020, CTR-FIN-030, SYS-DOC-010) ---

  Future<void> refreshParentWorkspace() async {
    _isLoadingRoleData = true;
    _roleDataError = null;
    notifyListeners();
    try {
      var mats = await _repo.listMaterials(
        centerId: _centerId,
        groupId: 10,
        token: _token,
      );
      if (mats.isEmpty && _mode == DataMode.mock) {
        mats = await _repo.listMaterials(
          centerId: 1,
          groupId: 10,
          token: _token,
        );
      }

      final results = await Future.wait([
        _repo.listParentChildren(centerId: _centerId, token: _token),
        _repo.listParentInvoices(centerId: _centerId, token: _token),
        _repo.listParentReceipts(centerId: _centerId, token: _token),
        _repo.listNotifications(
          centerId: _centerId,
          role: 'parent',
          token: _token,
        ),
        _repo.listPendingNps(
          centerId: _centerId,
          role: 'parent',
          token: _token,
        ),
        _repo.listCatalogBranches(),
        _repo.listTrialLeads(token: _token),
        _repo.listClassStories(centerId: _centerId, token: _token),
        _repo.listHomeworks(centerId: _centerId, token: _token),
        _repo.listCenterChats(centerId: _centerId, token: _token),
      ]);

      final children = results[0] as List<ParentChildSummary>;
      _parentChildren = children;
      _parentInvoices = results[1] as List<ParentInvoice>;
      _parentReceipts = results[2] as List<PaymentReceipt>;
      _notifications = results[3] as List<AppNotification>;
      _pendingNps = results[4] as List<LessonNpsPending>;
      _catalogBranches = results[5] as List<CatalogBranch>;
      _trialLeads = results[6] as List<TrialLead>;
      _classStories = results[7] as List<ClassStoryPost>;
      _homeworks = results[8] as List<HomeworkItem>;
      _centerChats = results[9] as List<CenterChatMessage>;
      _studentMaterials = mats;

      final attMap = <int, List<AttendanceRecordItem>>{};
      final schedMap = <int, List<ScheduleEventItem>>{};
      for (final c in children) {
        attMap[c.id] = await _repo.listChildAttendance(
          centerId: _centerId,
          childId: c.id,
          token: _token,
        );
        schedMap[c.id] = await _repo.listChildSchedule(
          centerId: _centerId,
          childId: c.id,
          token: _token,
        );
      }
      _childAttendanceByChild = attMap;
      _childScheduleByChild = schedMap;
    } catch (e) {
      _roleDataError = formatUserError(e, strings);
    } finally {
      _isLoadingRoleData = false;
      notifyListeners();
    }
  }

  Future<ParentChildSummary> addShadowChild({
    required String name,
    required int age,
  }) async {
    final child = await _repo.addShadowChild(
      centerId: _centerId,
      name: name,
      age: age,
      token: _token,
    );
    await refreshParentWorkspace();
    return child;
  }

  Future<void> submitAbsenceNotice({
    required int childId,
    required String dateLabel,
    required String reason,
  }) async {
    await _repo.submitAbsenceNotice(
      centerId: _centerId,
      childId: childId,
      dateLabel: dateLabel,
      reason: reason,
      token: _token,
    );
    await refreshParentWorkspace();
  }

  Future<ParentInvoice> payParentInvoice(
    int invoiceId, {
    ParentPaymentMethod method = ParentPaymentMethod.acquiringCard,
    int pointsToUse = 0,
  }) async {
    final paid = await _repo.payParentInvoice(
      centerId: _centerId,
      invoiceId: invoiceId,
      token: _token,
      method: method,
      pointsToUse: pointsToUse,
    );
    await refreshParentWorkspace();
    return paid;
  }

  // --- Лента урока (Class Story) и двустороннее ДЗ ---

  Future<ClassStoryPost> publishClassStory({
    required int groupId,
    int? lessonId,
    required String title,
    required String body,
    String attachmentLabel = '',
    int? materialId,
  }) async {
    final post = await _repo.publishClassStory(
      centerId: _centerId,
      groupId: groupId,
      lessonId: lessonId,
      title: title,
      body: body,
      attachmentLabel: attachmentLabel,
      materialId: materialId,
      token: _token,
    );
    _classStories = await _repo.listClassStories(
      centerId: _centerId,
      token: _token,
    );
    notifyListeners();
    return post;
  }

  Future<void> toggleStoryReaction(int storyId) async {
    final updated = await _repo.toggleStoryReaction(
      centerId: _centerId,
      storyId: storyId,
      token: _token,
    );
    _classStories = _classStories
        .map((s) => s.id == storyId ? updated : s)
        .toList();
    notifyListeners();
  }

  Future<HomeworkItem> submitHomework({
    required int homeworkId,
    required String answerText,
    String attachmentLabel = '',
  }) async {
    final updated = await _repo.submitHomework(
      centerId: _centerId,
      homeworkId: homeworkId,
      answerText: answerText,
      attachmentLabel: attachmentLabel,
      token: _token,
    );
    _homeworks = _homeworks
        .map((h) => h.id == homeworkId ? updated : h)
        .toList();
    if (_session?.role == 'student' && _rewardedHomeworkIds.add(homeworkId)) {
      _awardStudentXp(20);
    }
    notifyListeners();
    return updated;
  }

  Future<HomeworkItem> reviewHomework({
    required int homeworkId,
    required int grade,
    String feedback = '',
    bool needsRevision = false,
  }) async {
    final updated = await _repo.reviewHomework(
      centerId: _centerId,
      homeworkId: homeworkId,
      grade: grade,
      feedback: feedback,
      needsRevision: needsRevision,
      token: _token,
    );
    _homeworks = _homeworks
        .map((h) => h.id == homeworkId ? updated : h)
        .toList();
    notifyListeners();
    return updated;
  }

  // --- Контур Администратора / Владельца центра (CTR-DSH-010, NFR-CLI-010) ---

  Future<void> refreshAdminWorkspace() async {
    _isLoadingRoleData = true;
    _roleDataError = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _repo.loadCenterDashboard(centerId: _centerId, token: _token),
        _repo.listCenterIncidents(centerId: _centerId, token: _token),
        _repo.listCenterChats(centerId: _centerId, token: _token),
        _repo.listNotifications(
          centerId: _centerId,
          role: 'center_admin',
          token: _token,
        ),
        _repo.listTrialLeads(token: _token),
      ]);
      _centerDashboard = results[0] as CenterDashboardSummary;
      _centerIncidents = results[1] as List<CenterIncident>;
      _centerChats = results[2] as List<CenterChatMessage>;
      _notifications = results[3] as List<AppNotification>;
      _trialLeads = results[4] as List<TrialLead>;
    } catch (e) {
      _roleDataError = formatUserError(e, strings);
    } finally {
      _isLoadingRoleData = false;
      notifyListeners();
    }
  }

  Future<void> resolveIncident(int incidentId, {String note = ''}) async {
    await _repo.resolveCenterIncident(
      centerId: _centerId,
      incidentId: incidentId,
      note: note,
      token: _token,
    );
    await refreshAdminWorkspace();
  }

  Future<void> sendCenterChatMessage({
    required String text,
    String childName = '',
  }) async {
    final role = (_session?.role == 'center_admin' || _session?.role == 'owner')
        ? 'admin'
        : 'parent';
    await _repo.sendCenterChatMessage(
      centerId: _centerId,
      senderRole: role,
      text: text,
      childName: childName,
      token: _token,
    );
    _centerChats = await _repo.listCenterChats(
      centerId: _centerId,
      token: _token,
    );
    notifyListeners();
  }

  Future<String> checkInStudentByQr(String qrToken) async {
    final msg = await _repo.checkInStudentByQr(
      centerId: _centerId,
      qrToken: qrToken,
      token: _token,
    );
    await refreshAdminWorkspace();
    return msg;
  }

  // --- Разделы администратора центра (ученики, группы, штат, NPS) ---

  Future<List<CenterStudentRow>> listCenterStudents() =>
      _repo.listCenterStudents(centerId: _centerId, token: _token);

  Future<List<CenterGroupHealth>> listCenterGroups() =>
      _repo.listCenterGroups(centerId: _centerId, token: _token);

  Future<List<CenterStaffRow>> listCenterStaff() =>
      _repo.listCenterStaff(centerId: _centerId, token: _token);

  Future<CenterNpsSummary> loadCenterNps() =>
      _repo.loadCenterNps(centerId: _centerId, token: _token);

  Future<List<CenterChargeRow>> listCenterCharges() =>
      _repo.listCenterCharges(centerId: _centerId, token: _token);

  // --- Оценка качества уроков NPS (LRN-PRN-040) ---

  Future<void> submitLessonNps({
    required int lessonId,
    required int stars,
    String comment = '',
  }) async {
    final role = _session?.role ?? 'parent';
    await _repo.submitLessonNps(
      centerId: _centerId,
      lessonId: lessonId,
      stars: stars,
      comment: comment,
      role: role,
      token: _token,
    );
    _pendingNps = await _repo.listPendingNps(
      centerId: _centerId,
      role: role,
      token: _token,
    );
    _notifications = await _repo.listNotifications(
      centerId: _centerId,
      role: role,
      token: _token,
    );
    notifyListeners();
  }

  /// Оценка качества за период (POST /me/nps, POST /me/children/:sid/nps).
  Future<void> submitNps({
    required String kind,
    required int stars,
    String comment = '',
    int? childId,
  }) {
    return _repo.submitNps(
      centerId: _centerId,
      kind: kind,
      stars: stars,
      comment: comment,
      childId: childId,
      role: _session?.role ?? 'student',
      token: _token,
    );
  }

  Future<List<ParentRating>> listParentRatings() {
    return _repo.listParentRatings(centerId: _centerId, token: _token);
  }

  Future<List<AchievementBadge>> listChildBadges(int childId) {
    return _repo.listChildBadges(
        centerId: _centerId, childId: childId, token: _token);
  }

  Future<ParentRating> submitParentRating({
    required String targetKind,
    required String targetRef,
    required String targetLabel,
    required int stars,
    String comment = '',
  }) {
    return _repo.submitParentRating(
      centerId: _centerId,
      targetKind: targetKind,
      targetRef: targetRef,
      targetLabel: targetLabel,
      stars: stars,
      comment: comment,
      token: _token,
    );
  }

  Future<void> _reloadScheduleOnly() async {
    _historyCache.clear();
    final now = DateTime.now();
    _slots = await _repo.listScheduleSlots(
      centerId: _centerId,
      teacherId: _teacherId,
      fromDate: _fmtDate(now.subtract(const Duration(days: 1))),
      toDate: _fmtDate(now.add(const Duration(days: 6))),
      token: _token,
    );
    notifyListeners();
  }

  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
