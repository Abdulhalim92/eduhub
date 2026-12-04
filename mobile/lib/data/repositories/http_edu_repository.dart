import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../core/error/api_error.dart';
import '../models/auth_models.dart';
import '../models/journal_models.dart';
import '../models/salary_models.dart';
import 'edu_repository.dart';

/// Реальный HTTP-клиент к Go-бэкенду (backend/internal/server/server.go).
/// Примечание: в текущем backend для ролей teacher требуется расширение RBAC на сервере;
/// клиент полностью соответствует контракту DTO и заголовков из docs/tz/50-api.md.
class HttpEduRepository implements EduRepository {
  HttpEduRepository({
    required this.baseUrl,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  int _reqSeq = 0;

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
    final res = await _client.get(
      _uri('/me'),
      headers: _headers(token: token, locale: locale),
    );
    final data = _decodeResponse(res) as Map<String, dynamic>;
    return (data['memberships'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Membership.fromJson)
        .toList();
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
    required String title,
    required String kind,
    required String urlOrSize,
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
}
