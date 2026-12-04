import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../data/models/auth_models.dart';
import '../data/models/journal_models.dart';
import '../data/models/salary_models.dart';
import '../data/repositories/edu_repository.dart';
import '../data/repositories/http_edu_repository.dart';
import '../data/repositories/mock_edu_repository.dart';
import '../l10n/app_strings.dart';

enum DataMode { mock, api }

/// Единое состояние приложения «Линия» (авторизация, выбор роли, смена, расписание, тесты, зарплата).
class AppState extends ChangeNotifier {
  AppState({
    EduRepository? initialRepository,
    DataMode initialMode = DataMode.mock,
    String initialBaseUrl = 'http://localhost:8080',
  })  : _mode = initialMode,
        _baseUrl = initialBaseUrl,
        _repo = initialRepository ??
            (initialMode == DataMode.mock
                ? MockEduRepository()
                : HttpEduRepository(baseUrl: initialBaseUrl));

  AppLocale _locale = AppLocale.ru;
  DataMode _mode;
  String _baseUrl;
  EduRepository _repo;

  // Сессия и выбор членства (BR-035, BR-040)
  MobileSession? _session;
  String? _pendingSelectToken;
  List<Membership> _pendingMemberships = const [];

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

  AppLocale get locale => _locale;
  AppStrings get strings => AppStrings(_locale);
  DataMode get mode => _mode;
  String get baseUrl => _baseUrl;
  EduRepository get repo => _repo;

  MobileSession? get session => _session;
  String? get pendingSelectToken => _pendingSelectToken;
  List<Membership> get pendingMemberships => _pendingMemberships;
  bool get isAuthenticated => _session != null;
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

  void setLocale(AppLocale next) {
    if (_locale == next) return;
    _locale = next;
    notifyListeners();
  }

  void toggleLocale() {
    setLocale(_locale == AppLocale.ru ? AppLocale.tg : AppLocale.ru);
  }

  void configureDataSource(DataMode nextMode, {String? baseUrl}) {
    final nextUrl = (baseUrl ?? _baseUrl).trim();
    _mode = nextMode;
    if (nextUrl.isNotEmpty) {
      _baseUrl = nextUrl;
    }
    _repo = _mode == DataMode.mock
        ? MockEduRepository()
        : HttpEduRepository(baseUrl: _baseUrl);
    logout();
  }

  // --- Авторизация ---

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
    _session = null;
    _pendingSelectToken = null;
    _pendingMemberships = const [];
    _branches = const [];
    _activeShift = null;
    _groups = const [];
    _slots = const [];
    _tests = const [];
    _schemes = const [];
    _accruals = const [];
    _teacherDataError = null;
    notifyListeners();
  }

  Future<void> _activateSession(MobileSession sess) async {
    _session = sess;
    _pendingSelectToken = null;
    _pendingMemberships = const [];
    notifyListeners();

    if (sess.role == 'teacher') {
      await refreshTeacherWorkspace();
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
      ]);

      _branches = results[0] as List<BranchPoint>;
      _activeShift = results[1] as TeacherShift?;
      _groups = results[2] as List<TeacherGroup>;
      _slots = results[3] as List<LessonSlot>;
      _tests = results[4] as List<TeacherTest>;
      _schemes = results[5] as List<SalaryScheme>;
      _accruals = results[6] as List<SalaryAccrual>;
    } catch (e) {
      _teacherDataError = e.toString();
    } finally {
      _isLoadingTeacherData = false;
      notifyListeners();
    }
  }

  /// Определяет текущие GPS-координаты устройства через Geolocator (или выбрасывает пояснение).
  Future<({double lat, double lng})> resolveDeviceLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Служба геолокации отключена на устройстве');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception('Нет разрешения на доступ к геолокации');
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

  Future<LessonDetail> saveAttendance(
    int lessonId,
    List<AttendanceEntry> entries,
  ) async {
    return _repo.setAttendance(
      centerId: _centerId,
      lessonId: lessonId,
      entries: entries,
      token: _token,
    );
  }

  Future<LessonDto> conductLesson(int lessonId) async {
    final res = await _repo.conductLesson(
      centerId: _centerId,
      lessonId: lessonId,
      token: _token,
    );
    await refreshTeacherWorkspace();
    return res;
  }

  Future<PointBudget> getPointBudget(int groupId) {
    return _repo.getPointBudget(
      centerId: _centerId,
      groupId: groupId,
      token: _token,
    );
  }

  Future<int> grantPoints({
    required int groupId,
    required int studentId,
    required int amount,
    required String reason,
    int? lessonId,
  }) async {
    final remaining = await _repo.grantPoints(
      centerId: _centerId,
      groupId: groupId,
      studentId: studentId,
      amount: amount,
      reason: reason,
      lessonId: lessonId,
      token: _token,
    );
    _groups = await _repo.listTeacherGroups(_centerId, _teacherId, token: _token);
    notifyListeners();
    return remaining;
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
    required String title,
    required String kind,
    required String urlOrSize,
  }) {
    return _repo.addMaterial(
      centerId: _centerId,
      groupId: groupId,
      title: title,
      kind: kind,
      urlOrSize: urlOrSize,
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
