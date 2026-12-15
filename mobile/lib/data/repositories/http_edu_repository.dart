import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../core/error/api_error.dart';
import '../../core/grading/quiz_models.dart';
import '../../core/net/network_error.dart';
import '../../core/salary/accrual_query.dart';
import '../../core/salary/salary_calc.dart';
import '../models/auth_models.dart';
import '../models/billing_models.dart';
import '../models/course_models.dart';
import '../models/journal_models.dart';
import '../models/material_content_models.dart';
import '../models/material_models.dart';
import '../models/role_models.dart';
import '../models/salary_models.dart';
import '../models/salary_statement_models.dart';
import '../models/teacher_chat_models.dart';
import 'api_mappers.dart';
import 'edu_repository.dart';

/// Реальный HTTP-клиент к Go-бэкенду (backend/internal/server/server.go, без префикса /api/v1).
/// Все запросы идут через единый слой [_request]: заголовки (Authorization, Accept-Language,
/// X-Request-Id, Idempotency-Key), таймаут, разбор ошибок {code,message,fields} в [ApiException],
/// повтор только для GET (до двух повторов с экспоненциальной паузой).
class HttpEduRepository implements EduRepository {
  HttpEduRepository({
    required this.baseUrl,
    http.Client? client,
    Duration timeout = const Duration(seconds: 12),
    String Function()? localeProvider,
    this.retryBaseDelay = const Duration(milliseconds: 300),
    this.maxGetRetries = 2,
  })  : _client = client ?? http.Client(),
        _timeout = timeout,
        _localeProvider = localeProvider ?? (() => 'ru');

  final String baseUrl;
  final http.Client _client;
  final Duration _timeout;
  final String Function() _localeProvider;
  final Duration retryBaseDelay;
  final int maxGetRetries;

  final Map<String, Future<dynamic>> _inFlightGets = {};
  final Map<int, _ChargeRef> _chargeIndex = {};

  void close() => _client.close();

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

  /// Единая точка отправки. [idempotent] добавляет Idempotency-Key (переданный или новый).
  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String?>? query,
    Object? body,
    String? token,
    String? locale,
    bool idempotent = false,
    String? idempotencyKey,
  }) {
    final upper = method.toUpperCase();
    final key = idempotencyKey ?? (idempotent ? generateUuid() : null);
    if (upper != 'GET') {
      return _attempt(upper, path, query, body, token, locale, key);
    }
    // Параллельные одинаковые GET (экран тянет одно и то же из нескольких методов) делят один запрос.
    final shareKey = '${token ?? ''}|${_uri(path, query)}';
    final existing = _inFlightGets[shareKey];
    if (existing != null) return existing;
    final future = _getWithRetry(path, query, token, locale);
    _inFlightGets[shareKey] = future;
    future.then<void>(
      (_) {
        _inFlightGets.remove(shareKey);
      },
      onError: (Object _) {
        _inFlightGets.remove(shareKey);
      },
    );
    return future;
  }

  Future<dynamic> _getWithRetry(
    String path,
    Map<String, String?>? query,
    String? token,
    String? locale,
  ) async {
    var attempt = 0;
    while (true) {
      try {
        return await _attempt('GET', path, query, null, token, locale, null);
      } catch (e) {
        final retryable = isNetworkError(e) ||
            (e is ApiException && (e.statusCode ?? 0) >= 500);
        if (!retryable || attempt >= maxGetRetries) rethrow;
        await Future<void>.delayed(retryBaseDelay * (1 << attempt));
        attempt++;
      }
    }
  }

  Future<dynamic> _attempt(
    String method,
    String path,
    Map<String, String?>? query,
    Object? body,
    String? token,
    String? locale,
    String? idempotencyKey,
  ) async {
    final uri = _uri(path, query);
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Accept-Language': locale ?? _localeProvider(),
      'X-Request-Id': generateUuid(),
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (idempotencyKey != null && idempotencyKey.isNotEmpty)
        'Idempotency-Key': idempotencyKey,
    };
    final encoded = body == null ? null : jsonEncode(body);
    final http.Response res = await (switch (method) {
      'GET' => _client.get(uri, headers: headers),
      'POST' => _client.post(uri, headers: headers, body: encoded),
      'PUT' => _client.put(uri, headers: headers, body: encoded),
      'PATCH' => _client.patch(uri, headers: headers, body: encoded),
      'DELETE' => _client.delete(uri, headers: headers, body: encoded),
      _ => throw ArgumentError('Unsupported method $method'),
    })
        .timeout(
      _timeout,
      onTimeout: () =>
          throw TimeoutException('Превышено время ожидания ответа', _timeout),
    );
    return _decodeResponse(res);
  }

  dynamic _decodeResponse(http.Response res) {
    final text = utf8.decode(res.bodyBytes, allowMalformed: true);
    final ok = res.statusCode >= 200 && res.statusCode < 300;
    Object? decoded;
    var parsed = true;
    try {
      decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);
    } on FormatException {
      parsed = false;
    }
    if (ok) {
      if (!parsed) {
        throw ApiException(
          code: 'BAD_RESPONSE',
          message: 'Некорректный ответ сервера',
          statusCode: res.statusCode,
          requestId: res.headers['x-request-id'],
        );
      }
      return decoded;
    }
    final headerRequestId = res.headers['x-request-id'];
    if (parsed && decoded is Map<String, dynamic>) {
      final e = ApiException.fromJson(decoded, statusCode: res.statusCode);
      throw ApiException(
        code: e.code,
        message: e.message,
        fields: e.fields,
        requestId: e.requestId ?? headerRequestId,
        statusCode: res.statusCode,
      );
    }
    throw ApiException(
      code: 'HTTP_${res.statusCode}',
      message: 'Ошибка сервера (${res.statusCode})',
      statusCode: res.statusCode,
      requestId: headerRequestId,
    );
  }

  // --- Аутентификация и членства ---

  @override
  Future<void> requestOtp(String phone, {String locale = 'ru'}) async {
    await _request('POST', '/auth/otp/request',
        body: {'phone': phone}, locale: locale);
  }

  @override
  Future<OtpVerifyResult> verifyOtp(String phone, String code,
      {String locale = 'ru'}) async {
    final data = await _request('POST', '/auth/otp/verify',
        body: {'phone': phone, 'code': code}, locale: locale);
    return OtpVerifyResult.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<MobileSession> selectMembership({
    required String selectToken,
    required int tenantId,
    required String role,
    String locale = 'ru',
  }) async {
    final data = await _request('POST', '/auth/membership',
        token: selectToken,
        body: {'tenantId': tenantId, 'role': role},
        locale: locale);
    return MobileSession.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<MobileSession> loginWithPassword(String login, String password,
      {String locale = 'ru'}) async {
    final data = await _request('POST', '/auth/login',
            body: {'login': login, 'password': password}, locale: locale)
        as Map<String, dynamic>;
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
    final data = await _request('GET', '/me', token: token, locale: locale)
        as Map<String, dynamic>;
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
    await _request('POST', '/auth/password',
        token: token,
        locale: locale,
        body: {
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        });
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
    await _request('POST', '/auth/sessions/revoke-others', token: token);
  }

  @override
  Future<List<StaffInvitation>> listStaffInvitations(
      {required String token}) async {
    // Серверный эндпоинт приглашений сотрудников пока не выделен в mobile REST.
    return const [];
  }

  @override
  Future<StaffInvitation> respondStaffInvitation({
    required int invitationId,
    required bool accept,
    required String token,
  }) async {
    throw ApiException.notAvailable('Приглашения в сотрудники');
  }

  // --- Смена, группы, журнал (преподаватель) ---

  @override
  Future<List<BranchPoint>> listBranches(int centerId,
      {required String token}) async {
    final data =
        await _request('GET', '/centers/$centerId/branches', token: token);
    return asMapList(data)
        .map((b) => BranchPoint(
              name: (b['name'] ?? '').toString(),
              address: (b['address'] ?? '').toString(),
              lat: (b['lat'] as num? ?? 38.5598).toDouble(),
              lng: (b['lng'] as num? ?? 68.7870).toDouble(),
            ))
        .toList();
  }

  @override
  Future<TeacherGroup> setGroupCourse({
    required int centerId,
    required int groupId,
    int? courseId,
    bool copyHomework = false,
    required String token,
  }) async {
    // Контракт описан в docs/tz/50-api.md (learning.groups.course); на сервере метода пока нет.
    throw ApiException.notAvailable('Курс группы');
  }

  @override
  Future<List<TeacherGroup>> listTeacherGroups(int centerId, int teacherId,
      {required String token}) async {
    final data = await _request('GET', '/centers/$centerId/groups',
        token: token,
        query: {'teacherId': '$teacherId', 'status': 'active'});
    return asMapList(data).map(TeacherGroup.fromJson).toList();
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
      final data = await _request(
        'GET',
        '/centers/$centerId/groups/${g.id}/lessons',
        token: token,
        query: {'from': fromDate, 'to': toDate},
      ) as Map<String, dynamic>;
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
    final data = await _request('POST', '/centers/$centerId/groups/$groupId/lessons',
        token: token,
        body: {
          'date': date,
          if (teacherId != null) 'teacherId': teacherId,
          'adHoc': adHoc,
        });
    return LessonDto.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<LessonDetail> getLesson({
    required int centerId,
    required int lessonId,
    required String token,
  }) async {
    final data = await _request('GET', '/centers/$centerId/lessons/$lessonId',
        token: token);
    return LessonDetail.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<LessonDetail> setAttendance({
    required int centerId,
    required int lessonId,
    required List<AttendanceEntry> entries,
    required String token,
    String? idempotencyKey,
  }) async {
    final data = await _request(
      'PUT',
      '/centers/$centerId/lessons/$lessonId/attendance',
      token: token,
      idempotent: true,
      idempotencyKey: idempotencyKey,
      body: {'entries': entries.map((e) => e.toJson()).toList()},
    );
    return LessonDetail.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<LessonDto> conductLesson({
    required int centerId,
    required int lessonId,
    required String token,
  }) async {
    final data = await _request('PATCH', '/centers/$centerId/lessons/$lessonId',
        token: token);
    return LessonDto.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<LessonDto> startLesson({
    required int centerId,
    required int lessonId,
    required String token,
  }) async {
    // Старт урока с фиксацией времени в бэкенде пока не реализован.
    throw ApiException.notAvailable('Старт урока');
  }

  @override
  Future<PointBudget> getPointBudget({
    required int centerId,
    required int groupId,
    required String token,
  }) async {
    final data = await _request(
        'GET', '/centers/$centerId/groups/$groupId/point-budget',
        token: token);
    return PointBudget.fromJson(data as Map<String, dynamic>);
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
    String? idempotencyKey,
  }) async {
    final data = await _request(
      'POST',
      '/centers/$centerId/groups/$groupId/points',
      token: token,
      idempotent: true,
      idempotencyKey: idempotencyKey,
      body: {
        'studentId': studentId,
        'amount': amount,
        'reason': reason,
        if (lessonId != null) 'lessonId': lessonId,
      },
    ) as Map<String, dynamic>;
    return (data['remaining'] as num? ?? 0).toInt();
  }

  @override
  Future<int> grantPointsBatch({
    required int centerId,
    required int groupId,
    required List<int> studentIds,
    required int amountPerStudent,
    required String reason,
    int? lessonId,
    required String token,
  }) async {
    var remaining = 0;
    for (final studentId in studentIds) {
      remaining = await grantPoints(
        centerId: centerId,
        groupId: groupId,
        studentId: studentId,
        amount: amountPerStudent,
        reason: reason,
        lessonId: lessonId,
        token: token,
      );
    }
    return remaining;
  }

  @override
  Future<List<LessonMaterial>> listMaterials({
    required int centerId,
    required int groupId,
    required String token,
  }) async {
    // Эндпоинта материалов группы для преподавателя на сервере нет.
    return const [];
  }

  @override
  Future<List<LessonMaterial>> listMyMaterials({
    required int centerId,
    required String token,
  }) async {
    final data = await _request('GET', '/me/materials', token: token);
    return data is Map<String, dynamic> ? mapMaterials(data) : const [];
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
    throw ApiException.notAvailable('загрузка материалов');
  }

  @override
  Future<List<TeacherTest>> listTests(int centerId,
      {required String token}) async {
    // Списка тестов центра для преподавателя на сервере нет (есть POST и GET по id).
    return const [];
  }

  @override
  Future<List<TeacherTest>> listMyTests({
    required int centerId,
    required String token,
  }) async {
    final list = asMapList(await _request('GET', '/me/tests', token: token));
    final details = await Future.wait(list.map((t) async {
      final data = await _request('GET', '/me/tests/${t['id']}', token: token);
      return data is Map<String, dynamic> ? data : null;
    }));
    return [
      for (var i = 0; i < list.length; i++) mapStudentTest(list[i], details[i]),
    ];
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
    final data = await _request('POST', '/centers/$centerId/tests',
        token: token,
        idempotent: true,
        body: {
          if (groupId != null) 'groupId': groupId,
          if (lessonId != null) 'lessonId': lessonId,
          'title': title,
          'questions': questions.map((q) => q.toJson()).toList(),
        });
    return TeacherTest.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<List<SalaryScheme>> listSalarySchemes({
    required int centerId,
    required int teacherId,
    required String token,
  }) async {
    final data = await _request('GET', '/centers/$centerId/salary/schemes',
        token: token, query: {'teacherId': '$teacherId'});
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
    final data = await _request('GET', '/centers/$centerId/salary/accruals',
        token: token,
        query: {'teacherId': '$teacherId', 'from': fromDate, 'to': toDate});
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(SalaryAccrual.fromJson)
        .toList();
  }

  // --- Материалы: эндпоинтов на сервере пока нет (ApiException.notAvailable) ---

  /// REST (предлагается): GET /centers/:id/content. Сервер пока не реализован.
  @override
  Future<ContentPage> listContentPage({
    required int centerId,
    required ContentQuery query,
    int page = 1,
    int pageSize = 10,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): GET /centers/:id/topics. Сервер пока не реализован.
  @override
  Future<List<Topic>> listTopics({
    required int centerId,
    int? groupId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): GET /centers/:id/me/topics. Сервер пока не реализован.
  @override
  Future<List<Topic>> listMyTopics({
    required int centerId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  @override
  Future<CourseTest?> findCourseTestById({
    required int testId,
    required String token,
  }) async =>
      null;

  /// REST (предлагается): POST /centers/:id/topics. Сервер пока не реализован.
  @override
  Future<Topic> createTopic({
    required int centerId,
    required int groupId,
    required String title,
    String? lessonDate,
    int? lessonId,
    bool sequentialUnlock = false,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): PATCH /centers/:id/topics/:topicId. Сервер пока не реализован.
  @override
  Future<Topic> updateTopic({
    required int centerId,
    required int topicId,
    String? title,
    String? lessonDate,
    int? lessonId,
    bool clearLesson = false,
    bool? sequentialUnlock,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): POST /centers/:id/topics/:topicId/copy. Сервер пока не реализован.
  @override
  Future<Topic> copyTopicToGroup({
    required int centerId,
    required int topicId,
    required int targetGroupId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): POST|PATCH /centers/:id/items. Сервер пока не реализован.
  @override
  Future<ContentItem> saveContentItem({
    required int centerId,
    required ContentItem item,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): PATCH /centers/:id/items/:itemId/status. Сервер пока не реализован.
  @override
  Future<ContentItem> setContentStatus({
    required int centerId,
    required int itemId,
    required PublishStatus status,
    DateTime? openAt,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): POST /centers/:id/items/:itemId/duplicate. Сервер пока не реализован.
  @override
  Future<ContentItem> duplicateContentItem({
    required int centerId,
    required int itemId,
    required String copySuffix,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): GET /centers/:id/items/:itemId/content. Сервер пока не реализован.
  @override
  Future<MaterialDetail> getMaterialContent({
    required int centerId,
    required int itemId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): PUT /centers/:id/items/:itemId/content. Сервер пока не реализован.
  @override
  Future<MaterialVersion> saveMaterialContent({
    required int centerId,
    required int itemId,
    required MaterialEdit edit,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): GET /centers/:id/items/:itemId/versions. Сервер пока не реализован.
  @override
  Future<List<MaterialVersion>> listMaterialVersions({
    required int centerId,
    required int itemId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): POST /centers/:id/items/:itemId/versions/:number/restore.
  /// Сервер пока не реализован.
  @override
  Future<MaterialVersion> restoreMaterialVersion({
    required int centerId,
    required int itemId,
    required int versionNumber,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): GET /centers/:id/items/:itemId/submissions. Сервер пока не реализован.
  @override
  Future<List<AssignmentSubmission>> listAssignmentSubmissions({
    required int centerId,
    required int itemId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): GET /centers/:id/submissions?status=pending. Сервер пока не реализован.
  @override
  Future<List<AssignmentReviewItem>> listPendingAssignmentReviews({
    required int centerId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// REST (предлагается): POST /centers/:id/submissions/:submissionId/grade. Сервер пока не реализован.
  @override
  Future<AssignmentSubmission> gradeAssignmentSubmission({
    required int centerId,
    required int submissionId,
    required int points,
    String comment = '',
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы');

  /// Страница начислений. REST: GET /centers/:id/salary/accruals?teacherId&from&to.
  /// Пробел бэкенда: сервер понимает только from/to (без page/pageSize, course, branch,
  /// status, scheme и без поля status в ответе), поэтому список загружается один раз и
  /// фильтруется/режется на клиенте. Нужен серверный фильтр и пагинация.
  /// [centerId] обязателен: у репозитория нет списка центров (его знает TeachingOverviewService).
  @override
  Future<AccrualPage> listSalaryAccrualsPage({
    int? centerId,
    required int teacherId,
    required AccrualFilters filters,
    int page = 1,
    int pageSize = 15,
    required String token,
  }) async {
    if (centerId == null) {
      throw ApiException.notAvailable('начисления по всем центрам');
    }
    String? d(DateTime? v) => v == null
        ? null
        : '${v.year.toString().padLeft(4, '0')}-${v.month.toString().padLeft(2, '0')}-${v.day.toString().padLeft(2, '0')}';
    final list = await listSalaryAccruals(
      centerId: centerId,
      teacherId: teacherId,
      fromDate: d(filters.from),
      toDate: d(filters.to),
      token: token,
    );
    return queryAccruals(
      [
        for (final a in list)
          CenterAccrual(centerId: centerId, centerName: '#$centerId', accrual: a),
      ],
      filters,
      page: page,
      pageSize: pageSize,
    );
  }

  /// Договорённости об оплате. REST: GET /centers/:id/salary/schemes?teacherId= (схемы привязаны
  /// к группе) + GET /centers/:id/groups?teacherId= (чтобы назвать курс группы; запрос общий
  /// с экраном «Группы» благодаря дедупликации). Курсовая карточка строится на клиенте:
  /// условия первой группы курса — базовые, отличающиеся группы — переопределения.
  /// Переопределений по филиалу сервер не хранит. Нужен агрегированный GET /me/teaching/rate-cards.
  @override
  Future<List<RateCard>> listRateCards({
    required int centerId,
    required int teacherId,
    required String token,
  }) async {
    final results = await Future.wait([
      listSalarySchemes(
          centerId: centerId, teacherId: teacherId, token: token),
      listTeacherGroups(centerId, teacherId, token: token),
    ]);
    final schemes = results[0] as List<SalaryScheme>;
    final groups = results[1] as List<TeacherGroup>;
    final byCourse = <String, List<({TeacherGroup g, SalaryScheme s})>>{};
    for (final s in schemes) {
      final gid = s.groupId;
      if (gid == null) continue;
      final match = groups.where((g) => g.id == gid);
      if (match.isEmpty) continue;
      byCourse
          .putIfAbsent(match.first.course, () => [])
          .add((g: match.first, s: s));
    }
    RateTerms terms(SalaryScheme s) => RateTerms(
        type: s.type,
        rateDirams: s.rateDirams,
        percent: s.percent,
        lessonPriceDirams: s.lessonPriceDirams);
    var id = 0;
    return [
      for (final e in byCourse.entries)
        RateCard(
          id: ++id,
          centerId: centerId,
          course: e.key,
          terms: terms(e.value.first.s),
          groupOverrides: {
            for (final x in e.value.skip(1))
              if (terms(x.s) != terms(e.value.first.s)) x.g.id: terms(x.s),
          },
        ),
    ];
  }

  @override
  Future<List<SalaryPayout>> listTeacherPayouts({
    required int centerId,
    required int teacherId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('история выплат зарплаты');

  @override
  Future<SalaryPayout> emulateTeacherPayout({
    required int centerId,
    required int teacherId,
    required String periodLabel,
    required int amountDirams,
    required PayoutChannel channel,
    required String requisites,
    required String token,
  }) async =>
      throw ApiException.notAvailable('выплата зарплаты');

  @override
  Future<List<SalaryAdjustment>> listSalaryAdjustments({
    required int centerId,
    required int teacherId,
    required int year,
    required int month,
    required String token,
  }) async =>
      throw ApiException.notAvailable('ручные записи центра в ведомости');

  // --- Курсы преподавателя: эндпоинтов в backend/ пока нет (ТЗ: Q по каталогу курсов) ---

  @override
  Future<List<Course>> listMyCourses(
          {required int teacherId, required String token}) async =>
      throw ApiException.notAvailable('курсы преподавателя');

  @override
  Future<List<Course>> listCenterCourses(
          {required int centerId, required String token}) async =>
      throw ApiException.notAvailable('курсы центра');

  @override
  Future<Course> createCourse({
    required int teacherId,
    required String authorName,
    required String title,
    required String description,
    required String subject,
    required String level,
    required String token,
  }) async =>
      throw ApiException.notAvailable('создание курса');

  @override
  Future<LessonMaterial> addCourseMaterial({
    required int courseId,
    required String title,
    required String kind,
    required String urlOrSize,
    required String token,
  }) async =>
      throw ApiException.notAvailable('материалы курса');

  @override
  Future<CourseTest> createCourseTest({
    required int courseId,
    required String title,
    required GradingMode mode,
    required List<QuizQuestion> questions,
    required String token,
  }) async =>
      throw ApiException.notAvailable('тесты курса');

  @override
  Future<Course> transferCourseToCenter({
    required int courseId,
    required int centerId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('передача курса в центр');

  @override
  Future<List<TeacherChatPreview>> listTeacherChats(
          {required int teacherId, required String token}) async =>
      throw ApiException.notAvailable('чаты преподавателя');

  @override
  Future<List<TeacherChatMessage>> listTeacherChatMessages(
          {required int chatId, required String token}) async =>
      throw ApiException.notAvailable('чаты преподавателя');

  @override
  Future<TeacherChatMessage> sendTeacherChatMessage(
          {required int chatId,
          required String text,
          required String idempotencyKey,
          required String token}) async =>
      throw ApiException.notAvailable('чаты преподавателя');

  @override
  Future<void> markTeacherChatRead(
          {required int chatId, required String token}) async =>
      throw ApiException.notAvailable('чаты преподавателя');

  @override
  Future<List<TeacherChatContact>> listTeacherChatContacts(
          {required int teacherId, required String token}) async =>
      throw ApiException.notAvailable('чаты преподавателя');

  @override
  Future<List<ReviewItem>> listPendingReviews(
          {required int teacherId, required String token}) async =>
      throw ApiException.notAvailable('очередь проверки');

  @override
  Future<ReviewItem> gradeManualAnswer({
    required int submissionId,
    required int questionIndex,
    required int points,
    required String token,
  }) async =>
      throw ApiException.notAvailable('ручная проверка');

  @override
  Future<QuizScore> submitQuizAttempt({
    required int testId,
    required String studentName,
    required List<QuizAnswer> answers,
    required String token,
  }) async =>
      throw ApiException.notAvailable('сдача теста курса');

  @override
  Future<CourseSection> addCourseSection({
    required int courseId,
    required String title,
    required String token,
  }) async =>
      throw ApiException.notAvailable('разделы курса');

  @override
  Future<CourseLesson> addCourseLesson({
    required int courseId,
    required String sectionId,
    required String title,
    String dur = '45 мин',
    required String token,
  }) async =>
      throw ApiException.notAvailable('уроки курса');

  @override
  Future<CourseLessonItem> addCourseLessonItem({
    required int courseId,
    required String sectionId,
    required String lessonId,
    required MaterialUiType uiType,
    required String title,
    String meta = '',
    int? quizId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('элементы урока курса');

  @override
  Future<CourseTest> updateCourseTestMode({
    required int courseId,
    required int testId,
    required QuizSelectionMode selectionMode,
    int? questionCount,
    required String token,
  }) async =>
      throw ApiException.notAvailable('настройки теста курса');

  @override
  Future<Course> setCourseArchived({
    required int courseId,
    required bool archived,
    required String token,
  }) async =>
      throw ApiException.notAvailable('архив курса');

  @override
  Future<ContentItem> updateQuizGroupConfig({
    required int centerId,
    required int itemId,
    required QuizGroupConfig config,
    required String token,
  }) async =>
      throw ApiException.notAvailable('настройки теста группы');

  @override
  Future<ContentItem> toggleQuizGroupCopy({
    required int centerId,
    required int itemId,
    required bool asCopy,
    required String token,
  }) async =>
      throw ApiException.notAvailable('копия теста группы');

  @override
  Future<LessonDto> updateLessonNotes({
    required int centerId,
    required int lessonId,
    required String topic,
    required String homework,
    required String token,
  }) async {
    final data = await _request('PATCH', '/centers/$centerId/lessons/$lessonId',
        token: token,
        body: {'topic': topic.trim(), 'homework': homework.trim()});
    return LessonDto.fromJson(data as Map<String, dynamic>);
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
    final data = await _request('POST', '/me/tests/$testId/submit',
        token: token,
        idempotent: true,
        body: {'answers': answers}) as Map<String, dynamic>;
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

  // --- Уведомления (GET /me/notifications; признака «прочитано» на сервере нет) ---

  @override
  Future<List<AppNotification>> listNotifications({
    required int centerId,
    required String role,
    required String token,
  }) async {
    try {
      final data = await _request('GET', '/me/notifications', token: token);
      return asMapList(data).map(mapNotification).toList();
    } on ApiException catch (e) {
      // Уведомления второстепенны: отказ в доступе не должен ронять загрузку кабинета.
      if (e.statusCode == 403 || e.statusCode == 404) return const [];
      rethrow;
    }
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

  // --- Каталог ---

  @override
  Future<List<CatalogBranch>> listCatalogBranches({
    String? direction,
    int? childAge,
  }) async {
    final data = await _request('GET', '/catalog/branches', query: {
      'direction': direction,
      if (childAge != null) 'age': '$childAge',
    });
    return asMapList(data)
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
              offersTrial: b['offersTrial'] != false,
              nextIntakeDate: b['nextIntakeDate'] != null
                  ? DateTime.tryParse(b['nextIntakeDate'].toString())
                  : null,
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
    final data = await _request('POST', '/catalog/leads',
        idempotent: true,
        body: {
          'branchId': branchId,
          'childName': childName,
          'childAge': childAge,
          'direction': direction,
          'preferredTime': preferredTime,
          'phone': phone,
        }) as Map<String, dynamic>;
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

  // --- Контур Ученика (GET /me/schedule, /me/points, /me/charges, ...) ---

  /// Окно расписания: сегодня и две недели вперёд (сервер ограничивает 120 днями).
  Map<String, String?> _scheduleQuery() {
    final now = DateTime.now();
    return {
      'from': formatApiDate(now),
      'to': formatApiDate(now.add(const Duration(days: 13))),
    };
  }

  @override
  Future<StudentDashboard> loadStudentDashboard({
    required int centerId,
    required String token,
  }) async {
    final results = await Future.wait([
      _request('GET', '/me/points', token: token),
      _request('GET', '/me/schedule', token: token, query: _scheduleQuery()),
      _request('GET', '/me/charges', token: token),
    ]);
    return mapStudentDashboard(
      points: results[0] as Map<String, dynamic>,
      schedule: results[1] as Map<String, dynamic>,
      charges: asMapList(results[2]),
    );
  }

  @override
  Future<List<ScheduleEventItem>> listStudentSchedule({
    required int centerId,
    required String token,
  }) async {
    final data = await _request('GET', '/me/schedule',
        token: token, query: _scheduleQuery());
    return data is Map<String, dynamic> ? mapSchedule(data) : const [];
  }

  @override
  Future<List<PointHistoryItem>> listStudentPointHistory({
    required int centerId,
    required String token,
  }) async {
    final data = await _request('GET', '/me/points', token: token);
    return data is Map<String, dynamic> ? mapPointHistory(data) : const [];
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
    throw ApiException.notAvailable('обмен монет');
  }

  @override
  Future<List<AchievementBadge>> listStudentBadges({
    required int centerId,
    required String token,
  }) async {
    return const [];
  }

  /// Оплата месяца баллами самим учеником: POST /me/charges/pay-points.
  /// Сервер берёт ученика из токена; тело — группа, период (YYYY-MM) и число баллов.
  /// В интерфейсе [EduRepository] метода нет: экран оплаты ученика пока не реализован.
  Future<PaymentReceipt> payOwnChargeWithPoints({
    required int groupId,
    required String period,
    required int points,
    required String token,
  }) async {
    final data = await _request('POST', '/me/charges/pay-points',
        token: token,
        idempotent: true,
        body: {'groupId': groupId, 'period': period, 'points': points});
    return mapReceipt(data as Map<String, dynamic>,
        centerName: '', childName: '');
  }

  // --- Контур Родителя (GET /me/children, /me/children/:sid/...) ---

  Future<List<Map<String, dynamic>>> _children(String token) async =>
      asMapList(await _request('GET', '/me/children', token: token));

  @override
  Future<List<ParentChildSummary>> listParentChildren({
    required int centerId,
    required String token,
  }) async {
    final children = await _children(token);
    final finances = await Future.wait(children.map((c) async {
      final data = await _request(
          'GET', '/me/children/${c['studentId']}/finance',
          token: token);
      return data is Map<String, dynamic> ? data : null;
    }));
    return [
      for (var i = 0; i < children.length; i++)
        mapChild(children[i], finance: finances[i]),
    ];
  }

  @override
  Future<ParentChildSummary> addShadowChild({
    required int centerId,
    required String name,
    required int age,
    required String token,
  }) async {
    final data = await _request('POST', '/me/children',
        token: token,
        idempotent: true,
        body: {'name': name, 'age': age}) as Map<String, dynamic>;
    return ParentChildSummary(
      id: (data['id'] as num? ?? 0).toInt(),
      name: (data['name'] ?? name).toString(),
      groupName: (data['groupName'] ?? '').toString(),
      branchName: (data['branchName'] ?? '').toString(),
      coins: 0,
      attendancePct: kUnknownPct,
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
  Future<List<AchievementBadge>> listChildBadges({
    required int centerId,
    required int childId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('достижения ребёнка');

  @override
  Future<List<ScheduleEventItem>> listChildSchedule({
    required int centerId,
    required int childId,
    required String token,
  }) async {
    final data = await _request('GET', '/me/children/$childId/schedule',
        token: token, query: _scheduleQuery());
    return data is Map<String, dynamic> ? mapSchedule(data) : const [];
  }

  @override
  Future<void> submitAbsenceNotice({
    required int centerId,
    required int childId,
    required String dateLabel,
    required String reason,
    required String token,
  }) async {
    throw ApiException.notAvailable('уведомление о пропуске');
  }

  @override
  Future<List<ParentInvoice>> listParentInvoices({
    required int centerId,
    required String token,
  }) async {
    final children = await _children(token);
    final lists = await Future.wait(children.map((c) async {
      final childId = (c['studentId'] as num).toInt();
      final data =
          await _request('GET', '/me/children/$childId/charges', token: token);
      final group = c['group'] is Map<String, dynamic>
          ? c['group'] as Map<String, dynamic>
          : const <String, dynamic>{};
      final invoices = <ParentInvoice>[];
      for (final charge in asMapList(data)) {
        final invoice = mapCharge(
          charge,
          childId: childId,
          childName: (c['name'] ?? '').toString(),
          groupName: (group['id'] as num?)?.toInt() == (charge['groupId'] as num?)?.toInt()
              ? (group['name'] ?? '').toString()
              : '',
        );
        _chargeIndex[invoice.id] = _ChargeRef(
          childId: childId,
          groupId: (charge['groupId'] as num? ?? 0).toInt(),
          period: (charge['period'] ?? '').toString(),
        );
        invoices.add(invoice);
      }
      return invoices;
    }));
    return [for (final l in lists) ...l];
  }

  @override
  Future<ParentInvoice> payParentInvoice({
    required int centerId,
    required int invoiceId,
    required String token,
    ParentPaymentMethod method = ParentPaymentMethod.acquiringCard,
    int pointsToUse = 0,
  }) async {
    // На сервере есть только оплата баллами; эквайринг и касса фиксируются в центре.
    if (pointsToUse <= 0) {
      throw ApiException.notAvailable('оплата картой и наличными');
    }
    var ref = _chargeIndex[invoiceId];
    if (ref == null) {
      await listParentInvoices(centerId: centerId, token: token);
      ref = _chargeIndex[invoiceId];
    }
    if (ref == null) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Счёт не найден',
        statusCode: 404,
      );
    }
    await _request('POST', '/me/children/${ref.childId}/pay-points',
        token: token,
        idempotent: true,
        body: {
          'groupId': ref.groupId,
          'period': ref.period,
          'points': pointsToUse,
        });
    final invoices = await listParentInvoices(centerId: centerId, token: token);
    final updated = invoices.where((i) => i.id == invoiceId);
    if (updated.isEmpty) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Счёт не найден',
        statusCode: 404,
      );
    }
    return updated.first.copyWith(pointsUsed: pointsToUse);
  }

  @override
  Future<List<PaymentReceipt>> listParentReceipts({
    required int centerId,
    required String token,
  }) async {
    final children = await _children(token);
    final lists = await Future.wait(children.map((c) async {
      final data = await _request(
          'GET', '/me/children/${c['studentId']}/finance',
          token: token);
      if (data is! Map<String, dynamic>) return <PaymentReceipt>[];
      return asMapList(data['receipts'])
          .map((r) => mapReceipt(
                r,
                centerName: (c['centerName'] ?? '').toString(),
                childName: (c['name'] ?? '').toString(),
              ))
          .toList();
    }));
    return [for (final l in lists) ...l];
  }

  // --- Помесячные начисления и приём оплаты ---
  // На сервере есть чтение начислений, оплата баллами и сверка/сторно центра. Приём карты,
  // p2p и наличных от родителя, настройки способов и отказ по платежу пока без эндпоинтов.

  @override
  Future<List<MonthlyCharge>> listMonthlyCharges({
    required int centerId,
    required String role,
    required String token,
  }) async {
    if (role == 'student') {
      final results = await Future.wait([
        _request('GET', '/me/charges', token: token),
        _request('GET', '/me/schedule', token: token, query: _scheduleQuery()),
      ]);
      final schedule = results[1];
      final group = schedule is Map<String, dynamic> &&
              schedule['group'] is Map<String, dynamic>
          ? schedule['group'] as Map<String, dynamic>
          : const <String, dynamic>{};
      final groupId = (group['id'] as num?)?.toInt();
      return [
        for (final c in asMapList(results[0]))
          mapMonthlyCharge(
            c,
            childId: (c['studentId'] as num? ?? 0).toInt(),
            childName: '',
            groupName: groupId != null && groupId == (c['groupId'] as num?)?.toInt()
                ? (group['name'] ?? '').toString()
                : '',
            centerId: centerId,
          ),
      ];
    }
    final children = await _children(token);
    final lists = await Future.wait(children.map((c) async {
      final childId = (c['studentId'] as num).toInt();
      final data =
          await _request('GET', '/me/children/$childId/charges', token: token);
      final group = c['group'] is Map<String, dynamic>
          ? c['group'] as Map<String, dynamic>
          : const <String, dynamic>{};
      final out = <MonthlyCharge>[];
      for (final charge in asMapList(data)) {
        final sameGroup = (group['id'] as num?)?.toInt() ==
            (charge['groupId'] as num?)?.toInt();
        final mapped = mapMonthlyCharge(
          charge,
          childId: childId,
          childName: (c['name'] ?? '').toString(),
          groupName: sameGroup ? (group['name'] ?? '').toString() : '',
          centerId: (c['centerId'] as num?)?.toInt() ?? centerId,
        );
        _chargeIndex[mapped.id] = _ChargeRef(
          childId: childId,
          groupId: mapped.groupId,
          period: mapped.period,
        );
        out.add(mapped);
      }
      return out;
    }));
    return [for (final l in lists) ...l];
  }

  @override
  Future<CenterPaymentSettings> loadPaymentSettings({
    required int centerId,
    required String token,
  }) async {
    throw ApiException.notAvailable('способы приёма оплаты центра');
  }

  @override
  Future<CardPayResult> payByCard({
    required int centerId,
    required int chargeId,
    required int amountDirams,
    int pointsToUse = 0,
    required String idempotencyKey,
    required CardCheckout card,
    String? threeDsCode,
    required String token,
  }) async {
    throw ApiException.notAvailable('оплата картой (эквайринг центра)');
  }

  @override
  Future<ChargePayment> submitTransferPayment({
    required int centerId,
    required int chargeId,
    required int amountDirams,
    int pointsToUse = 0,
    required String idempotencyKey,
    required String txNo,
    required String cardLast4,
    required DateTime transferDate,
    bool hasScreenshot = false,
    required String token,
  }) async {
    throw ApiException.notAvailable('сообщение о переводе');
  }

  @override
  Future<ChargePayment> requestCashPayment({
    required int centerId,
    required int chargeId,
    required int amountDirams,
    int pointsToUse = 0,
    required String idempotencyKey,
    required String token,
  }) async {
    throw ApiException.notAvailable('заявка на оплату наличными');
  }

  @override
  Future<ChargePayment> payChargeWithPoints({
    required int centerId,
    required int chargeId,
    required int pointsToUse,
    required String idempotencyKey,
    required String role,
    required String token,
  }) async {
    if (pointsToUse <= 0) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Укажите число баллов',
        fields: {'points': 'required'},
      );
    }
    var ref = _chargeIndex[chargeId];
    if (ref == null) {
      await listMonthlyCharges(centerId: centerId, role: role, token: token);
      ref = _chargeIndex[chargeId];
    }
    if (ref == null) {
      throw const ApiException(
          code: 'NOT_FOUND', message: 'Счёт не найден', statusCode: 404);
    }
    final body = {
      'groupId': ref.groupId,
      'period': ref.period,
      'points': pointsToUse,
    };
    final data = await _request(
      'POST',
      role == 'student'
          ? '/me/charges/pay-points'
          : '/me/children/${ref.childId}/pay-points',
      token: token,
      idempotencyKey: idempotencyKey,
      body: body,
    );
    final receipt = data is Map<String, dynamic>
        ? mapReceipt(data, centerName: '', childName: '')
        : null;
    return ChargePayment(
      id: receipt?.paymentId ?? 0,
      centerId: centerId,
      chargeId: chargeId,
      childId: ref.childId,
      childName: '',
      groupName: '',
      period: ref.period,
      method: PayMethod.points,
      status: PaymentStatus.accepted,
      moneyDirams: 0,
      pointsUsed: pointsToUse,
      pointsDirams: receipt?.originalAmountDirams ?? 0,
      createdAt: DateTime.now(),
      idempotencyKey: idempotencyKey,
      receiptNumber: receipt?.receiptNumber ?? '',
    );
  }

  @override
  Future<List<ChargePayment>> listMyPayments({
    required int centerId,
    required String role,
    int? chargeId,
    required String token,
  }) async {
    // Списка платежей родителя на сервере нет: история видна через чеки (listParentReceipts).
    return const [];
  }

  @override
  Future<ChargePayment> emulateCenterConfirmation({
    required int centerId,
    required int paymentId,
    required String token,
  }) async {
    throw ApiException.notAvailable('демо-подтверждение (только mock)');
  }

  @override
  Future<List<ChargePayment>> listCenterPayments({
    required int centerId,
    PaymentStatus? status,
    required String token,
  }) async {
    final data =
        await _request('GET', '/centers/$centerId/payments', token: token);
    final all = [
      for (final p in asMapList(data)) mapCenterPayment(p, centerId: centerId),
    ];
    return status == null ? all : all.where((p) => p.status == status).toList();
  }

  @override
  Future<ChargePayment> recordCashPayment({
    required int centerId,
    required int paymentId,
    required String cashierName,
    required String shiftLabel,
    required String token,
  }) async {
    throw ApiException.notAvailable('внесение заявки в кассу');
  }

  @override
  Future<ChargePayment> reconcileCenterPayment({
    required int centerId,
    required int paymentId,
    bool selfConfirm = false,
    required String token,
  }) async {
    final data = await _request(
      'POST',
      '/centers/$centerId/payments/$paymentId/reconcile',
      token: token,
      idempotent: true,
      body: {'selfConfirm': selfConfirm},
    );
    return mapCenterPayment(data as Map<String, dynamic>, centerId: centerId);
  }

  @override
  Future<ChargePayment> rejectCenterPayment({
    required int centerId,
    required int paymentId,
    required String reason,
    required String token,
  }) async {
    throw ApiException.notAvailable('отказ по платежу');
  }

  @override
  Future<ChargePayment> reverseCenterPayment({
    required int centerId,
    required int paymentId,
    required String reason,
    required String token,
  }) async {
    final data = await _request(
      'POST',
      '/centers/$centerId/payments/$paymentId/refund',
      token: token,
      idempotent: true,
      body: {'reason': reason},
    );
    return mapCenterPayment(data as Map<String, dynamic>, centerId: centerId);
  }

  // --- Оценка качества (NPS): POST /me/nps, POST /me/children/:sid/nps ---

  @override
  Future<List<LessonNpsPending>> listPendingNps({
    required int centerId,
    required String role,
    required String token,
  }) async {
    // Списка «ожидающих оценки» на сервере нет: оценка ставится за месяц, а не за урок.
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
  }) {
    // Сервер принимает оценку месяца, а не урока: lessonId не передаётся.
    return submitNps(
      centerId: centerId,
      kind: 'monthly',
      stars: stars,
      comment: comment,
      role: role,
      token: token,
    );
  }

  @override
  Future<void> submitNps({
    required int centerId,
    required String kind,
    required int stars,
    String comment = '',
    int? childId,
    required String role,
    required String token,
  }) async {
    final body = {'kind': kind, 'stars': stars, 'comment': comment};
    if (role == 'parent') {
      if (childId == null) {
        throw const ApiException(
          code: 'VALIDATION',
          message: 'Не выбран ребёнок',
          fields: {'childId': 'Выберите ребёнка'},
          statusCode: 400,
        );
      }
      await _request('POST', '/me/children/$childId/nps',
          token: token, idempotent: true, body: body);
      return;
    }
    await _request('POST', '/me/nps',
        token: token, idempotent: true, body: body);
  }

  @override
  Future<List<ParentRating>> listParentRatings({
    required int centerId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('оценки центра и курса');

  @override
  Future<ParentRating> submitParentRating({
    required int centerId,
    required String targetKind,
    required String targetRef,
    required String targetLabel,
    required int stars,
    String comment = '',
    required String token,
  }) async =>
      throw ApiException.notAvailable('оценка центра и курса');

  // --- Функции без эндпоинтов на сервере (NOT_AVAILABLE) ---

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
    throw ApiException.notAvailable('лента урока');
  }

  @override
  Future<ClassStoryPost> toggleStoryReaction({
    required int centerId,
    required int storyId,
    required String token,
  }) async {
    throw ApiException.notAvailable('реакции в ленте урока');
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
    throw ApiException.notAvailable('отправка домашнего задания');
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
    throw ApiException.notAvailable('проверка домашнего задания');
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
  Future<List<CenterStudentRow>> listCenterStudents({
    required int centerId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('ученики центра');

  @override
  Future<List<CenterGroupHealth>> listCenterGroups({
    required int centerId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('группы центра');

  @override
  Future<List<CenterStaffRow>> listCenterStaff({
    required int centerId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('штат центра');

  @override
  Future<CenterNpsSummary> loadCenterNps({
    required int centerId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('NPS центра');

  @override
  Future<List<CenterChargeRow>> listCenterCharges({
    required int centerId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('начисления центра');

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
    throw ApiException.notAvailable('обработка сигналов центра');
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
    throw ApiException.notAvailable('чат с администратором');
  }

  @override
  Future<String> checkInStudentByQr({
    required int centerId,
    required String qrToken,
    required String token,
  }) async {
    throw ApiException.notAvailable('QR-чек-ин');
  }

  @override
  Future<TrialLead> updateTrialLeadStatus({
    required int centerId,
    required int leadId,
    required String status,
    required String token,
  }) async {
    throw ApiException.notAvailable('CRM заявок');
  }
}

/// Привязка счёта родителя к ребёнку, группе и периоду (для POST pay-points).
class _ChargeRef {
  const _ChargeRef({
    required this.childId,
    required this.groupId,
    required this.period,
  });

  final int childId;
  final int groupId;
  final String period;
}
