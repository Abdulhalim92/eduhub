import '../models/auth_models.dart';
import '../models/journal_models.dart';
import '../models/role_models.dart';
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
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String token,
    String locale = 'ru',
  });
  Future<List<UserDeviceSession>> listActiveSessions({required String token});
  Future<void> revokeOtherSessions({required String token});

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
  Future<LessonDto> updateLessonNotes({
    required int centerId,
    required int lessonId,
    required String topic,
    required String homework,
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
  Future<List<PointTransaction>> listPointTransactions({
    required int centerId,
    required int groupId,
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
    int? lessonId,
    required String title,
    required String kind,
    required String urlOrSize,
    String textContent = '',
    String attachmentName = '',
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
  Future<TestAttemptResult> submitTestAttempt({
    required int centerId,
    required int testId,
    required List<int> answers,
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

  // --- Уведомления (SYS-NTF-010) ---
  Future<List<AppNotification>> listNotifications({
    required int centerId,
    required String role,
    required String token,
  });
  Future<void> markNotificationRead({
    required int centerId,
    required int notificationId,
    required String role,
    required String token,
  });
  Future<void> markAllNotificationsRead({
    required int centerId,
    required String role,
    required String token,
  });

  // --- Каталог центров и пробные заявки (LRN-CAT-010, CTR-CRM-010) ---
  Future<List<CatalogBranch>> listCatalogBranches({
    String? direction,
    int? childAge,
  });
  Future<TrialLead> submitTrialLead({
    required int branchId,
    required String childName,
    required int childAge,
    required String direction,
    required String preferredTime,
    required String phone,
  });
  Future<List<TrialLead>> listTrialLeads({required String token});

  // --- Контур Ученика (LRN-PRN-030, BR-036) ---
  Future<StudentDashboard> loadStudentDashboard({
    required int centerId,
    required String token,
  });
  Future<List<ScheduleEventItem>> listStudentSchedule({
    required int centerId,
    required String token,
  });
  Future<List<PointHistoryItem>> listStudentPointHistory({
    required int centerId,
    required String token,
  });
  Future<List<RewardItem>> listRewards({
    required int centerId,
    required String token,
  });
  Future<RewardItem> redeemReward({
    required int centerId,
    required int rewardId,
    required String token,
  });
  Future<List<AchievementBadge>> listStudentBadges({
    required int centerId,
    required String token,
  });

  // --- Контур Родителя и оплата (LRN-PRN-010, LRN-PRN-020, CTR-FIN-030, SYS-DOC-010) ---
  Future<List<ParentChildSummary>> listParentChildren({
    required int centerId,
    required String token,
  });
  Future<ParentChildSummary> addShadowChild({
    required int centerId,
    required String name,
    required int age,
    required String token,
  });
  Future<List<AttendanceRecordItem>> listChildAttendance({
    required int centerId,
    required int childId,
    required String token,
  });
  Future<List<ScheduleEventItem>> listChildSchedule({
    required int centerId,
    required int childId,
    required String token,
  });
  Future<void> submitAbsenceNotice({
    required int centerId,
    required int childId,
    required String dateLabel,
    required String reason,
    required String token,
  });
  Future<List<ParentInvoice>> listParentInvoices({
    required int centerId,
    required String token,
  });
  Future<ParentInvoice> payParentInvoice({
    required int centerId,
    required int invoiceId,
    required String token,
    ParentPaymentMethod method = ParentPaymentMethod.acquiringCard,
    int pointsToUse = 0,
  });
  Future<List<PaymentReceipt>> listParentReceipts({
    required int centerId,
    required String token,
  });

  // --- Оценка качества уроков NPS (LRN-PRN-040) ---
  Future<List<LessonNpsPending>> listPendingNps({
    required int centerId,
    required String role,
    required String token,
  });
  Future<void> submitLessonNps({
    required int centerId,
    required int lessonId,
    required int stars,
    String comment = '',
    required String role,
    required String token,
  });

  // --- Лента урока (Class Story, стиль ClassDojo без ЛС с учителем) ---
  Future<List<ClassStoryPost>> listClassStories({
    required int centerId,
    int? groupId,
    required String token,
  });
  Future<ClassStoryPost> publishClassStory({
    required int centerId,
    required int groupId,
    int? lessonId,
    required String title,
    required String body,
    String attachmentLabel = '',
    int? materialId,
    required String token,
  });
  Future<ClassStoryPost> toggleStoryReaction({
    required int centerId,
    required int storyId,
    required String token,
  });

  // --- Двусторонние домашние задания ---
  Future<List<HomeworkItem>> listHomeworks({
    required int centerId,
    int? groupId,
    int? studentId,
    required String token,
  });
  Future<HomeworkItem> submitHomework({
    required int centerId,
    required int homeworkId,
    required String answerText,
    String attachmentLabel = '',
    required String token,
  });
  Future<HomeworkItem> reviewHomework({
    required int centerId,
    required int homeworkId,
    required int grade,
    String feedback = '',
    bool needsRevision = false,
    required String token,
  });

  // --- Мобильный контур администратора / владельца центра (CTR-DSH-010, NFR-CLI-010) ---
  Future<CenterDashboardSummary> loadCenterDashboard({
    required int centerId,
    required String token,
  });
  Future<List<CenterIncident>> listCenterIncidents({
    required int centerId,
    required String token,
  });
  Future<CenterIncident> resolveCenterIncident({
    required int centerId,
    required int incidentId,
    String note = '',
    required String token,
  });
  Future<List<CenterChatMessage>> listCenterChats({
    required int centerId,
    required String token,
  });
  Future<CenterChatMessage> sendCenterChatMessage({
    required int centerId,
    required String senderRole,
    required String text,
    String childName = '',
    required String token,
  });
  Future<String> checkInStudentByQr({
    required int centerId,
    required String qrToken,
    required String token,
  });
  Future<TrialLead> updateTrialLeadStatus({
    required int centerId,
    required int leadId,
    required String status,
    required String token,
  });
}
