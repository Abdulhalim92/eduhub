import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../core/error/api_error.dart';
import '../core/error/error_formatter.dart';
import '../core/gamification/lesson_path_logic.dart';
import '../core/net/network_error.dart';
import '../core/outbox/outbox.dart';
import '../core/grading/quiz_models.dart';
import '../core/storage/app_preferences.dart';
import '../data/models/auth_models.dart';
import '../data/models/course_models.dart';
import '../data/models/journal_models.dart';
import '../data/models/material_content_models.dart';
import '../data/models/material_models.dart';
import '../data/models/profile_models.dart';
import '../data/models/role_models.dart';
import '../data/models/salary_models.dart';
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

  // Локальный редактируемый профиль (аватар, контактная информация).
  UserProfile _profile = UserProfile.empty;

  // Способ получения зарплаты преподавателем (локально, задаёт сам преподаватель).
  TeacherPayoutMethod _payoutMethod = const TeacherPayoutMethod();

  // Рабочее состояние преподавателя
  bool _isLoadingTeacherData = false;
  String? _teacherDataError;
  List<BranchPoint> _branches = const [];
  TeacherShift? _activeShift;
  List<TeacherGroup> _groups = const [];
  List<LessonSlot> _slots = const [];
  List<TeacherTest> _tests = const [];
  List<SalaryScheme> _schemes = const [];
  List<SalaryAccrual> _accruals = const [];

  // Уведомления, каталог, NPS и контуры Ученик / Родитель
  List<AppNotification> _notifications = const [];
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
  Set<int> _completedPathItemIds = {};
  final Map<int, TestAttemptResult> _completedTestResults = {};
  final Map<int, QuizScore> _completedCourseQuizScores = {};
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
  List<Membership> get pendingMemberships => _pendingMemberships;
  bool get isAuthenticated => _session != null;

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
  TeacherShift? get activeShift => _activeShift;
  List<TeacherGroup> get groups => _groups;
  List<LessonSlot> get slots => _slots;
  List<TeacherTest> get tests => _tests;
  List<SalaryScheme> get schemes => _schemes;
  List<SalaryAccrual> get accruals => _accruals;

  List<AppNotification> get notifications => _notifications;
  int get unreadNotificationsCount =>
      _notifications.where((n) => !n.read).length;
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
  Set<int> get completedPathItemIds =>
      Set<int>.unmodifiable(_completedPathItemIds);
  CoursePathSummary studentLessonPath([DateTime? now]) =>
      LessonPathEngine.buildStudentPath(
        topics: _studentTopics,
        completedItemIds: _completedPathItemIds,
        now: now ?? DateTime.now(),
      );
  TestAttemptResult? testResultFor(int testId) => _completedTestResults[testId];
  QuizScore? courseQuizScoreFor(int quizId) =>
      _completedCourseQuizScores[quizId];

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

  Future<List<SalaryPayout>> listTeacherPayouts() {
    return _repo.listTeacherPayouts(
      centerId: _centerId,
      teacherId: _teacherId,
      token: _token,
    );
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

  /// Открывает экран переключения центра/роли без повторного ввода телефона (NFR-CLI-020).
  void beginMembershipSwitch() {
    final current = _session;
    if (current == null) return;
    _pendingSelectToken = current.token;
    _pendingMemberships = current.memberships;
    _session = null;
    notifyListeners();
  }

  void cancelMembershipSelection() {
    _pendingSelectToken = null;
    _pendingMemberships = const [];
    notifyListeners();
  }

  void logout() {
    teaching.clear();
    _session = null;
    _pendingSelectToken = null;
    _pendingMemberships = const [];
    _profile = UserProfile.empty;
    _payoutMethod = const TeacherPayoutMethod();
    _branches = const [];
    _activeShift = null;
    _groups = const [];
    _slots = const [];
    _tests = const [];
    _schemes = const [];
    _accruals = const [];
    _notifications = const [];
    _studentDashboard = null;
    _studentMaterials = const [];
    _studentTopics = const [];
    _studentSchedule = const [];
    _studentPointHistory = const [];
    _rewards = const [];
    _studentBadges = const [];
    _completedPathItemIds = {};
    _completedTestResults.clear();
    _completedCourseQuizScores.clear();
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
    _pendingSelectToken = null;
    _pendingMemberships = const [];
    _profile = await _prefs.loadProfile(sess.accountId) ?? UserProfile.empty;
    _payoutMethod = await _prefs.loadPayoutMethod(sess.accountId) ??
        const TeacherPayoutMethod();
    if (sess.role == 'student') {
      _studentBonusXp = await _prefs.loadStudentBonusXp(sess.accountId);
      _completedPathItemIds =
          await _prefs.loadStudentPathCompletedIds(sess.accountId);
    } else {
      _studentBonusXp = 0;
      _completedPathItemIds = {};
    }
    await _prefs.saveSession(sess);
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
    notifyListeners();

    try {
      final now = DateTime.now();
      final fromDate = _fmtDate(now.subtract(const Duration(days: 1)));
      final toDate = _fmtDate(now.add(const Duration(days: 6)));

      final results = await Future.wait([
        _repo.listBranches(_centerId, token: _token),
        _repo.currentShift(_centerId, _teacherId, token: _token),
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
      ]);

      _branches = results[0] as List<BranchPoint>;
      _activeShift = results[1] as TeacherShift?;
      _groups = results[2] as List<TeacherGroup>;
      _slots = results[3] as List<LessonSlot>;
      _tests = results[4] as List<TeacherTest>;
      _schemes = results[5] as List<SalaryScheme>;
      _accruals = results[6] as List<SalaryAccrual>;
      _notifications = results[7] as List<AppNotification>;
      _classStories = results[8] as List<ClassStoryPost>;
      _homeworks = results[9] as List<HomeworkItem>;
    } catch (e) {
      _teacherDataError = formatUserError(e, strings);
    } finally {
      _isLoadingTeacherData = false;
      notifyListeners();
    }
  }

  /// Определяет текущие GPS-координаты устройства через Geolocator.
  Future<({double lat, double lng})> resolveDeviceLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception(strings.tr(
        'Служба геолокации отключена на устройстве',
        'Хизматрасонии геомакон дар дастгоҳ хомӯш аст',
      ));
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception(strings.tr(
        'Нет разрешения на доступ к геолокации',
        'Иҷозати дастрасӣ ба геомакон нест',
      ));
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 8),
      ),
    );
    return (lat: pos.latitude, lng: pos.longitude);
  }

  Future<TeacherShift> startShift({
    required String branch,
    required double lat,
    required double lng,
  }) async {
    final shift = await _repo.startShift(
      centerId: _centerId,
      teacherId: _teacherId,
      branch: branch,
      lat: lat,
      lng: lng,
      token: _token,
      locale: _locale.code,
    );
    _activeShift = shift;
    notifyListeners();
    return shift;
  }

  Future<void> endShift() async {
    final shift = _activeShift;
    if (shift == null) return;
    await _repo.endShift(
      centerId: _centerId,
      shiftId: shift.id,
      token: _token,
    );
    _activeShift = null;
    notifyListeners();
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
  Future<LessonDto> startLesson(int lessonId) {
    return _repo.startLesson(
      centerId: _centerId,
      lessonId: lessonId,
      token: _token,
    );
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

  Future<Course> transferCourseToCenter(int courseId, int centerId) =>
      _repo.transferCourseToCenter(
          courseId: courseId, centerId: centerId, token: _token);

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
      _markQuizPathItemsCompleted(testId);
      await refreshStudentWorkspace();
    } else {
      notifyListeners();
    }
    return res;
  }

  void _markQuizPathItemsCompleted(int quizId) {
    var changed = false;
    for (final topic in _studentTopics) {
      for (final item in topic.items) {
        if (item.kind == ContentKind.quiz && item.quizId == quizId) {
          if (_completedPathItemIds.add(item.id)) {
            changed = true;
          }
        }
      }
    }
    if (changed) {
      final accountId = _session?.accountId ?? 0;
      if (accountId > 0) {
        unawaited(
          _prefs.saveStudentPathCompletedIds(accountId, _completedPathItemIds),
        );
      }
    }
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
      if (accountId > 0 && _completedPathItemIds.isEmpty) {
        _completedPathItemIds =
            await _prefs.loadStudentPathCompletedIds(accountId);
      }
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
      for (final testId in _completedTestResults.keys) {
        _markQuizPathItemsCompleted(testId);
      }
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

  /// Отмечает узел «Пути уроков» завершённым, сохраняет локально и начисляет XP за шаг.
  Future<bool> completePathNode(ContentItem item, {int? xpOverride}) async {
    final added = _completedPathItemIds.add(item.id);
    if (!added) return false;
    final accountId = _session?.accountId ?? 0;
    if (accountId > 0) {
      await _prefs.saveStudentPathCompletedIds(
        accountId,
        _completedPathItemIds,
      );
    }
    if (_session?.role == 'student') {
      final xp = xpOverride ??
          switch (item.kind) {
            ContentKind.material => 10,
            ContentKind.assignment => 20,
            ContentKind.quiz => 25,
          };
      _awardStudentXp(xp);
    }
    notifyListeners();
    return true;
  }

  Future<MaterialDetail?> loadStudentMaterialDetail(int itemId) async {
    try {
      return await materials.detail(itemId);
    } on ApiException catch (e) {
      if (e.isNotAvailable) return null;
      rethrow;
    }
  }

  Future<CourseTest?> findCourseTestForPathItem(int quizId) =>
      _repo.findCourseTestById(testId: quizId, token: _token);

  Future<QuizScore> submitPathCourseQuiz({
    required ContentItem pathItem,
    required CourseTest test,
    required List<QuizAnswer> answers,
  }) async {
    final score = await _repo.submitQuizAttempt(
      testId: test.id,
      studentName: effectiveName.isNotEmpty
          ? effectiveName
          : (_studentDashboard?.studentName ?? 'Ученик'),
      answers: answers,
      token: _token,
    );
    _completedCourseQuizScores[test.id] = score;
    final xp = score.percent >= 80 ? 25 : (score.percent >= 50 ? 15 : 10);
    await completePathNode(pathItem, xpOverride: xp);
    return score;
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
