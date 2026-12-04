import '../models/auth_models.dart';
import '../models/journal_models.dart';
import '../models/salary_models.dart';

/// Контракт доступа к данным мобильного приложения «Линия».
/// Реализован двумя провайдерами: MockEduRepository (локальный stateful mock) и HttpEduRepository (Go REST API).
abstract class EduRepository {
  // --- Аутентификация и членства (SYS-ACC-030, SYS-ACC-010, BR-035) ---
  Future<void> requestOtp(String phone, {String locale = 'ru'});
  Future<OtpVerifyResult> verifyOtp(String phone, String code,
      {String locale = 'ru'});
  Future<MobileSession> selectMembership({
    required String selectToken,
    required int tenantId,
    required String role,
    String locale = 'ru',
  });
  Future<MobileSession> loginWithPassword(String login, String password,
      {String locale = 'ru'});
  Future<List<Membership>> loadMyMemberships({
    required String token,
    String locale = 'ru',
  });

  // --- Смена и гео-чек-ин (LRN-TCH-010) ---
  Future<List<BranchPoint>> listBranches(int centerId, {required String token});
  Future<TeacherShift?> currentShift(int centerId, int teacherId,
      {required String token});
  Future<TeacherShift> startShift({
    required int centerId,
    required int teacherId,
    required String branch,
    required double lat,
    required double lng,
    required String token,
    String locale = 'ru',
  });
  Future<TeacherShift> endShift({
    required int centerId,
    required int shiftId,
    required String token,
  });

  // --- Группы, расписание и журнал (LRN-TCH-020, LRN-TCH-030, LRN-TCH-040) ---
  Future<List<TeacherGroup>> listTeacherGroups(int centerId, int teacherId,
      {required String token});
  Future<List<LessonSlot>> listScheduleSlots({
    required int centerId,
    required int teacherId,
    required String fromDate,
    required String toDate,
    required String token,
  });
  Future<LessonDto> openLesson({
    required int centerId,
    required int groupId,
    required String date,
    int? teacherId,
    bool adHoc = false,
    required String token,
  });
  Future<LessonDetail> getLesson({
    required int centerId,
    required int lessonId,
    required String token,
  });
  Future<LessonDetail> setAttendance({
    required int centerId,
    required int lessonId,
    required List<AttendanceEntry> entries,
    required String token,
  });
  Future<LessonDto> conductLesson({
    required int centerId,
    required int lessonId,
    required String token,
  });

  // --- Бонусные баллы группы (LRN-TCH-040) ---
  Future<PointBudget> getPointBudget({
    required int centerId,
    required int groupId,
    required String token,
  });
  Future<int> grantPoints({
    required int centerId,
    required int groupId,
    required int studentId,
    required int amount,
    required String reason,
    int? lessonId,
    required String token,
  });

  // --- Материалы и тесты (LRN-TCH-030) ---
  Future<List<LessonMaterial>> listMaterials({
    required int centerId,
    required int groupId,
    required String token,
  });
  Future<LessonMaterial> addMaterial({
    required int centerId,
    required int groupId,
    required String title,
    required String kind,
    required String urlOrSize,
    required String token,
  });
  Future<List<TeacherTest>> listTests(int centerId, {required String token});
  Future<TeacherTest> createTest({
    required int centerId,
    int? groupId,
    int? lessonId,
    required String title,
    required List<TestQuestion> questions,
    required String token,
  });

  // --- Зарплата преподавателя (CTR-PAY-010, CTR-PAY-030) ---
  Future<List<SalaryScheme>> listSalarySchemes({
    required int centerId,
    required int teacherId,
    required String token,
  });
  Future<List<SalaryAccrual>> listSalaryAccruals({
    required int centerId,
    required int teacherId,
    String? fromDate,
    String? toDate,
    required String token,
  });
}
