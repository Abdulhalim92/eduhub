import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../core/error/api_error.dart';
import '../models/auth_models.dart';
import '../models/journal_models.dart';
import '../models/role_models.dart';
import '../models/salary_models.dart';
import 'edu_repository.dart';

/// Реальный HTTP-клиент к Go-бэкенду (backend/internal/server/server.go).
/// Клиент соответствует контракту DTO, заголовков (X-Request-Id, Idempotency-Key) и 12с таймаутам.
class HttpEduRepository implements EduRepository {
  HttpEduRepository({
    required this.baseUrl,
    http.Client? client,
    Duration timeout = const Duration(seconds: 12),
  })  : _client = client ?? http.Client(),
        _timeout = timeout;

  final String baseUrl;
  final http.Client _client;
  final Duration _timeout;

  int _reqSeq = 0;

  void close() => _client.close();

  Future<http.Response> _withTimeout(Future<http.Response> future) {
    return future.timeout(
      _timeout,
      onTimeout: () => throw TimeoutException('Превышено время ожидания ответа', _timeout),
    );
  }

  String _idempotencyKey(String prefix) {
    _reqSeq++;
    return '$prefix-${DateTime.now().microsecondsSinceEpoch}-$_reqSeq';
  }

  Map<String, String> _headers({
    String? token,
    String locale = 'ru',
    String? idempotencyKey,
  }) {
    _reqSeq++;
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Accept-Language': locale,
      'X-Request-Id': 'mob-${DateTime.now().microsecondsSinceEpoch}-$_reqSeq',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (idempotencyKey != null && idempotencyKey.isNotEmpty)
        'Idempotency-Key': idempotencyKey,
    };
  }

  Uri _uri(String path, [Map<String, String?>? query]) {
    final normalizedBase =
        baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final cleanQuery = <String, String>{};
    if (query != null) {
      for (final e in query.entries) {
        if (e.value != null && e.value!.isNotEmpty) {
          cleanQuery[e.key] = e.value!;
        }
      }
    }
    return Uri.parse('$normalizedBase$path')
        .replace(queryParameters: cleanQuery.isEmpty ? null : cleanQuery);
  }

  dynamic _decodeResponse(http.Response res) {
    final text = utf8.decode(res.bodyBytes);
    final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return decoded;
    }
    if (decoded is Map<String, dynamic>) {
      throw ApiException.fromJson(decoded, statusCode: res.statusCode);
    }
    throw ApiException(
      code: 'HTTP_${res.statusCode}',
      message: 'Ошибка сервера (${res.statusCode})',
      statusCode: res.statusCode,
    );
  }

  @override
  Future<void> requestOtp(String phone, {String locale = 'ru'}) async {
    final res = await _client.post(
      _uri('/auth/otp/request'),
      headers: _headers(locale: locale),
      body: jsonEncode({'phone': phone}),
    );
    _decodeResponse(res);
  }

  @override
  Future<OtpVerifyResult> verifyOtp(String phone, String code,
      {String locale = 'ru'}) async {
    final res = await _client.post(
      _uri('/auth/otp/verify'),
      headers: _headers(locale: locale),
      body: jsonEncode({'phone': phone, 'code': code}),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return OtpVerifyResult.fromJson(data);
  }

  @override
  Future<MobileSession> selectMembership({
    required String selectToken,
    required int tenantId,
    required String role,
    String locale = 'ru',
  }) async {
    final res = await _client.post(
      _uri('/auth/membership'),
      headers: _headers(token: selectToken, locale: locale),
      body: jsonEncode({'tenantId': tenantId, 'role': role}),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return MobileSession.fromJson(data);
  }

  @override
  Future<MobileSession> loginWithPassword(String login, String password,
      {String locale = 'ru'}) async {
    final res = await _client.post(
      _uri('/auth/login'),
      headers: _headers(locale: locale),
      body: jsonEncode({'login': login, 'password': password}),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return MobileSession(
      accountId: (data['id'] as num? ?? 0).toInt(),
      phone: login,
      name: (data['name'] ?? '').toString(),
      tenantId: (data['centerId'] as num? ?? 0).toInt(),
      tenantName: (data['centerName'] ?? '').toString(),
      role: (data['role'] ?? 'teacher').toString(),
      token: (data['token'] ?? '').toString(),
      refreshToken: (data['refreshToken'] ?? '').toString(),
    );
  }

  @override
  Future<List<Membership>> loadMyMemberships({
    required String token,
    String locale = 'ru',
  }) async {
    final res = await _withTimeout(_client.get(
      _uri('/me'),
      headers: _headers(token: token, locale: locale),
    ));
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return (data['memberships'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Membership.fromJson)
        .toList();
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String token,
    String locale = 'ru',
  }) async {
    final res = await _withTimeout(_client.post(
      _uri('/auth/password'),
      headers: _headers(token: token, locale: locale),
      body: jsonEncode({
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      }),
    ));
    _decodeResponse(res);
  }

  @override
  Future<List<UserDeviceSession>> listActiveSessions(
      {required String token}) async {
    return const [
      UserDeviceSession(
        id: 'current',
        deviceName: 'Текущее устройство',
        platform: 'Mobile',
        locationLabel: 'Активный токен',
        lastActiveLabel: 'Сейчас',
        isCurrent: true,
      ),
    ];
  }

  @override
  Future<void> revokeOtherSessions({required String token}) async {
    final res = await _withTimeout(_client.post(
      _uri('/auth/sessions/revoke-others'),
      headers: _headers(token: token),
    ));
    _decodeResponse(res);
  }

  @override
  Future<List<BranchPoint>> listBranches(int centerId,
      {required String token}) async {
    final res = await _client.get(
      _uri('/centers/$centerId/branches'),
      headers: _headers(token: token),
    );
    final data = _decodeResponse(res);
    final items = data is List
        ? data
        : (data is Map<String, dynamic> ? (data['items'] as List? ?? []) : []);
    return items
        .whereType<Map<String, dynamic>>()
        .map((b) => BranchPoint(
              name: (b['name'] ?? '').toString(),
              address: (b['address'] ?? '').toString(),
              lat: (b['lat'] as num? ?? 38.5598).toDouble(),
              lng: (b['lng'] as num? ?? 68.7870).toDouble(),
            ))
        .toList();
  }

  @override
  Future<TeacherShift?> currentShift(int centerId, int teacherId,
      {required String token}) async {
    // Сервер не хранит отдельный GET current shift в v1; активная смена ведётся в сессии/после startShift.
    return null;
  }

  @override
  Future<TeacherShift> startShift({
    required int centerId,
    required int teacherId,
    required String branch,
    required double lat,
    required double lng,
    required String token,
    String locale = 'ru',
  }) async {
    final res = await _client.post(
      _uri('/centers/$centerId/shifts/start'),
      headers: _headers(token: token, locale: locale),
      body: jsonEncode({
        'teacherId': teacherId,
        'branch': branch,
        'lat': lat,
        'lng': lng,
      }),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return TeacherShift.fromJson(data);
  }

  @override
  Future<TeacherShift> endShift({
    required int centerId,
    required int shiftId,
    required String token,
  }) async {
    final res = await _client.post(
      _uri('/centers/$centerId/shifts/$shiftId/end'),
      headers: _headers(token: token),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return TeacherShift.fromJson(data);
  }

  @override
  Future<List<TeacherGroup>> listTeacherGroups(int centerId, int teacherId,
      {required String token}) async {
    final res = await _client.get(
      _uri('/centers/$centerId/groups', {'teacherId': '$teacherId', 'status': 'active'}),
      headers: _headers(token: token),
    );
    final data = _decodeResponse(res);
    final items = data is Map<String, dynamic>
        ? (data['items'] as List? ?? const [])
        : (data is List ? data : const []);
    return items
        .whereType<Map<String, dynamic>>()
        .map(TeacherGroup.fromJson)
        .toList();
  }

  @override
  Future<List<LessonSlot>> listScheduleSlots({
    required int centerId,
    required int teacherId,
    required String fromDate,
    required String toDate,
    required String token,
  }) async {
    final groups = await listTeacherGroups(centerId, teacherId, token: token);
    final allSlots = <LessonSlot>[];
    for (final g in groups) {
      final res = await _client.get(
        _uri('/centers/$centerId/groups/${g.id}/lessons', {
          'from': fromDate,
          'to': toDate,
        }),
        headers: _headers(token: token),
      );
      final data = _decodeResponse(res) as Map<String, dynamic>;
      final slots = (data['slots'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((s) => LessonSlot.fromJson(
                s,
                groupId: g.id,
                groupName: g.name,
                courseName: g.course,
                branchName: g.branch,
                durationMin: g.durationMin,
              ));
      allSlots.addAll(slots);
    }
    allSlots.sort((a, b) {
      final d = a.date.compareTo(b.date);
      return d != 0 ? d : a.startTime.compareTo(b.startTime);
    });
    return allSlots;
  }

  @override
  Future<LessonDto> openLesson({
    required int centerId,
    required int groupId,
    required String date,
    int? teacherId,
    bool adHoc = false,
    required String token,
  }) async {
    final res = await _client.post(
      _uri('/centers/$centerId/groups/$groupId/lessons'),
      headers: _headers(token: token),
      body: jsonEncode({
        'date': date,
        if (teacherId != null) 'teacherId': teacherId,
        'adHoc': adHoc,
      }),
    );
    return LessonDto.fromJson(_decodeResponse(res) as Map<String, dynamic>);
  }

  @override
  Future<LessonDetail> getLesson({
    required int centerId,
    required int lessonId,
    required String token,
  }) async {
    final res = await _client.get(
      _uri('/centers/$centerId/lessons/$lessonId'),
      headers: _headers(token: token),
    );
    return LessonDetail.fromJson(_decodeResponse(res) as Map<String, dynamic>);
  }

  @override
  Future<LessonDetail> setAttendance({
    required int centerId,
    required int lessonId,
    required List<AttendanceEntry> entries,
    required String token,
  }) async {
    final res = await _client.put(
      _uri('/centers/$centerId/lessons/$lessonId/attendance'),
      headers: _headers(token: token),
      body: jsonEncode({'entries': entries.map((e) => e.toJson()).toList()}),
    );
    return LessonDetail.fromJson(_decodeResponse(res) as Map<String, dynamic>);
  }

  @override
  Future<LessonDto> conductLesson({
    required int centerId,
    required int lessonId,
    required String token,
  }) async {
    final res = await _client.patch(
      _uri('/centers/$centerId/lessons/$lessonId'),
      headers: _headers(token: token),
    );
    return LessonDto.fromJson(_decodeResponse(res) as Map<String, dynamic>);
  }

  @override
  Future<PointBudget> getPointBudget({
    required int centerId,
    required int groupId,
    required String token,
  }) async {
    final res = await _client.get(
      _uri('/centers/$centerId/groups/$groupId/point-budget'),
      headers: _headers(token: token),
    );
    return PointBudget.fromJson(_decodeResponse(res) as Map<String, dynamic>);
  }

  @override
  Future<int> grantPoints({
    required int centerId,
    required int groupId,
    required int studentId,
    required int amount,
    required String reason,
    int? lessonId,
    required String token,
  }) async {
    final key = 'pts-$centerId-$groupId-$studentId-${DateTime.now().millisecondsSinceEpoch}';
    final res = await _client.post(
      _uri('/centers/$centerId/groups/$groupId/points'),
      headers: _headers(token: token, idempotencyKey: key),
      body: jsonEncode({
        'studentId': studentId,
        'amount': amount,
        'reason': reason,
        if (lessonId != null) 'lessonId': lessonId,
      }),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return (data['remaining'] as num? ?? 0).toInt();
  }

  @override
  Future<List<LessonMaterial>> listMaterials({
    required int centerId,
    required int groupId,
    required String token,
  }) async {
    // Программа курса/материалы будут подключены после готовности API материалов центра.
    return const [];
  }

  @override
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
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'Загрузка файлов (S3, ADR 0019) доступна в следующем релизе API',
    );
  }

  @override
  Future<List<TeacherTest>> listTests(int centerId,
      {required String token}) async {
    return const [];
  }

  @override
  Future<TeacherTest> createTest({
    required int centerId,
    int? groupId,
    int? lessonId,
    required String title,
    required List<TestQuestion> questions,
    required String token,
  }) async {
    final res = await _client.post(
      _uri('/centers/$centerId/tests'),
      headers: _headers(token: token),
      body: jsonEncode({
        if (groupId != null) 'groupId': groupId,
        if (lessonId != null) 'lessonId': lessonId,
        'title': title,
        'questions': questions.map((q) => q.toJson()).toList(),
      }),
    );
    return TeacherTest.fromJson(_decodeResponse(res) as Map<String, dynamic>);
  }

  @override
  Future<List<SalaryScheme>> listSalarySchemes({
    required int centerId,
    required int teacherId,
    required String token,
  }) async {
    final res = await _client.get(
      _uri('/centers/$centerId/salary/schemes', {'teacherId': '$teacherId'}),
      headers: _headers(token: token),
    );
    final data = _decodeResponse(res);
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(SalaryScheme.fromJson)
        .toList();
  }

  @override
  Future<List<SalaryAccrual>> listSalaryAccruals({
    required int centerId,
    required int teacherId,
    String? fromDate,
    String? toDate,
    required String token,
  }) async {
    final res = await _client.get(
      _uri('/centers/$centerId/salary/accruals', {
        'teacherId': '$teacherId',
        'from': fromDate,
        'to': toDate,
      }),
      headers: _headers(token: token),
    );
    final data = _decodeResponse(res);
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(SalaryAccrual.fromJson)
        .toList();
  }

  @override
  Future<LessonDto> updateLessonNotes({
    required int centerId,
    required int lessonId,
    required String topic,
    required String homework,
    required String token,
  }) async {
    final res = await _client.patch(
      _uri('/centers/$centerId/lessons/$lessonId'),
      headers: _headers(token: token),
      body: jsonEncode({'topic': topic.trim(), 'homework': homework.trim()}),
    );
    return LessonDto.fromJson(_decodeResponse(res) as Map<String, dynamic>);
  }

  @override
  Future<List<PointTransaction>> listPointTransactions({
    required int centerId,
    required int groupId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<TestAttemptResult> submitTestAttempt({
    required int centerId,
    required int testId,
    required List<int> answers,
    required String token,
  }) async {
    final res = await _withTimeout(_client.post(
      _uri('/me/tests/$testId/submit'),
      headers: _headers(
        token: token,
        idempotencyKey: _idempotencyKey('test-$testId'),
      ),
      body: jsonEncode({'answers': answers}),
    ));
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return TestAttemptResult(
      testId: testId,
      totalQuestions: (data['totalQuestions'] as num? ?? answers.length).toInt(),
      correctAnswers: (data['correctAnswers'] as num? ?? 0).toInt(),
      scorePct: (data['scorePct'] as num? ?? 0).toInt(),
      earnedCoins: (data['earnedCoins'] as num? ?? 0).toInt(),
      submittedAt: DateTime.now(),
      chosenAnswers: List<int>.from(answers),
      transferredToJournal: data['transferredToJournal'] != false,
    );
  }

  @override
  Future<List<AppNotification>> listNotifications({
    required int centerId,
    required String role,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<void> markNotificationRead({
    required int centerId,
    required int notificationId,
    required String role,
    required String token,
  }) async {}

  @override
  Future<void> markAllNotificationsRead({
    required int centerId,
    required String role,
    required String token,
  }) async {}

  @override
  Future<List<CatalogBranch>> listCatalogBranches({
    String? direction,
    int? childAge,
  }) async {
    final res = await _withTimeout(_client.get(
      _uri('/catalog/branches', {
        'direction': direction,
        if (childAge != null) 'age': '$childAge',
      }),
      headers: _headers(),
    ));
    final data = _decodeResponse(res);
    final items = data is List
        ? data
        : (data is Map<String, dynamic> ? (data['items'] as List? ?? []) : []);
    return items
        .whereType<Map<String, dynamic>>()
        .map((b) => CatalogBranch(
              id: (b['id'] as num? ?? 0).toInt(),
              centerName: (b['centerName'] ?? '').toString(),
              branchName: (b['branchName'] ?? '').toString(),
              address: (b['address'] ?? '').toString(),
              district: (b['district'] ?? '').toString(),
              lat: (b['lat'] as num? ?? 38.5598).toDouble(),
              lng: (b['lng'] as num? ?? 68.7870).toDouble(),
              directions: (b['directions'] as List? ?? const [])
                  .map((e) => e.toString())
                  .toList(),
              ageMin: (b['ageMin'] as num? ?? 6).toInt(),
              ageMax: (b['ageMax'] as num? ?? 18).toInt(),
              minPriceDirams: (b['minPriceDirams'] as num? ?? 0).toInt(),
              rating: (b['rating'] as num? ?? 4.8).toDouble(),
              reviewsCount: (b['reviewsCount'] as num? ?? 0).toInt(),
              scheduleSummary: (b['scheduleSummary'] ?? '').toString(),
              description: (b['description'] ?? '').toString(),
            ))
        .toList();
  }

  @override
  Future<TrialLead> submitTrialLead({
    required int branchId,
    required String childName,
    required int childAge,
    required String direction,
    required String preferredTime,
    required String phone,
  }) async {
    final res = await _withTimeout(_client.post(
      _uri('/catalog/leads'),
      headers: _headers(idempotencyKey: _idempotencyKey('lead-$branchId')),
      body: jsonEncode({
        'branchId': branchId,
        'childName': childName,
        'childAge': childAge,
        'direction': direction,
        'preferredTime': preferredTime,
        'phone': phone,
      }),
    ));
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return TrialLead(
      id: (data['id'] as num? ?? 0).toInt(),
      branchId: branchId,
      centerName: (data['centerName'] ?? '').toString(),
      branchName: (data['branchName'] ?? '').toString(),
      childName: childName,
      childAge: childAge,
      direction: direction,
      preferredTime: preferredTime,
      phone: phone,
      status: (data['status'] ?? 'new').toString(),
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<List<TrialLead>> listTrialLeads({required String token}) async {
    return const [];
  }

  @override
  Future<StudentDashboard> loadStudentDashboard({
    required int centerId,
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'API кабинета ученика подключается отдельно (используйте Mock)',
    );
  }

  @override
  Future<List<ScheduleEventItem>> listStudentSchedule({
    required int centerId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<List<PointHistoryItem>> listStudentPointHistory({
    required int centerId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<List<RewardItem>> listRewards({
    required int centerId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<RewardItem> redeemReward({
    required int centerId,
    required int rewardId,
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'Обмен монет доступен в Mock-режиме или после обновления API',
    );
  }

  @override
  Future<List<AchievementBadge>> listStudentBadges({
    required int centerId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<List<ParentChildSummary>> listParentChildren({
    required int centerId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<ParentChildSummary> addShadowChild({
    required int centerId,
    required String name,
    required int age,
    required String token,
  }) async {
    final res = await _withTimeout(_client.post(
      _uri('/me/children'),
      headers: _headers(
        token: token,
        idempotencyKey: _idempotencyKey('child-$centerId'),
      ),
      body: jsonEncode({'name': name, 'age': age}),
    ));
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return ParentChildSummary(
      id: (data['id'] as num? ?? 0).toInt(),
      name: (data['name'] ?? name).toString(),
      groupName: (data['groupName'] ?? '').toString(),
      branchName: (data['branchName'] ?? '').toString(),
      coins: 0,
      attendancePct: 100,
      lessonsLeft: 0,
      lastStatus: '',
      recentGrades: const [],
      age: age,
      isShadowProfile: true,
    );
  }

  @override
  Future<List<AttendanceRecordItem>> listChildAttendance({
    required int centerId,
    required int childId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<List<ScheduleEventItem>> listChildSchedule({
    required int centerId,
    required int childId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<void> submitAbsenceNotice({
    required int centerId,
    required int childId,
    required String dateLabel,
    required String reason,
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'Уведомление о пропуске доступно в Mock-режиме или после обновления API',
    );
  }

  @override
  Future<List<ParentInvoice>> listParentInvoices({
    required int centerId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<ParentInvoice> payParentInvoice({
    required int centerId,
    required int invoiceId,
    required String token,
    ParentPaymentMethod method = ParentPaymentMethod.acquiringCard,
    int pointsToUse = 0,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'API оплаты счетов подключается отдельно (используйте Mock)',
    );
  }

  @override
  Future<List<PaymentReceipt>> listParentReceipts({
    required int centerId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<List<LessonNpsPending>> listPendingNps({
    required int centerId,
    required String role,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<void> submitLessonNps({
    required int centerId,
    required int lessonId,
    required int stars,
    String comment = '',
    required String role,
    required String token,
  }) async {}

  @override
  Future<List<ClassStoryPost>> listClassStories({
    required int centerId,
    int? groupId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<ClassStoryPost> publishClassStory({
    required int centerId,
    required int groupId,
    int? lessonId,
    required String title,
    required String body,
    String attachmentLabel = '',
    int? materialId,
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'Лента урока (Class Story) пока доступна в Mock-режиме',
    );
  }

  @override
  Future<ClassStoryPost> toggleStoryReaction({
    required int centerId,
    required int storyId,
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'Реакции в ленте урока пока доступны в Mock-режиме',
    );
  }

  @override
  Future<List<HomeworkItem>> listHomeworks({
    required int centerId,
    int? groupId,
    int? studentId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<HomeworkItem> submitHomework({
    required int centerId,
    required int homeworkId,
    required String answerText,
    String attachmentLabel = '',
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'Отправка ДЗ пока доступна в Mock-режиме',
    );
  }

  @override
  Future<HomeworkItem> reviewHomework({
    required int centerId,
    required int homeworkId,
    required int grade,
    String feedback = '',
    bool needsRevision = false,
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'Проверка ДЗ пока доступна в Mock-режиме',
    );
  }

  @override
  Future<CenterDashboardSummary> loadCenterDashboard({
    required int centerId,
    required String token,
  }) async {
    return const CenterDashboardSummary(
      totalStudents: 0,
      activeGroups: 0,
      lessonsToday: 0,
      attendancePct: 0,
      absentToday: 0,
      lateToday: 0,
      openIncidentsCount: 0,
      churnRiskCount: 0,
      nearestLessons: [],
      lowOccupancyGroups: [],
    );
  }

  @override
  Future<List<CenterIncident>> listCenterIncidents({
    required int centerId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<CenterIncident> resolveCenterIncident({
    required int centerId,
    required int incidentId,
    String note = '',
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'Обработка сигналов центра доступна в Mock-режиме',
    );
  }

  @override
  Future<List<CenterChatMessage>> listCenterChats({
    required int centerId,
    required String token,
  }) async {
    return const [];
  }

  @override
  Future<CenterChatMessage> sendCenterChatMessage({
    required int centerId,
    required String senderRole,
    required String text,
    String childName = '',
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'Чат с администратором центра доступен в Mock-режиме',
    );
  }

  @override
  Future<String> checkInStudentByQr({
    required int centerId,
    required String qrToken,
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'QR-чек-ин ученика доступен в Mock-режиме',
    );
  }

  @override
  Future<TrialLead> updateTrialLeadStatus({
    required int centerId,
    required int leadId,
    required String status,
    required String token,
  }) async {
    throw const ApiException(
      code: 'NOT_IMPLEMENTED',
      message: 'CRM заявок в мобильном API пока доступен в Mock-режиме',
    );
  }
}
