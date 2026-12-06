import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/error/error_formatter.dart';
import 'package:liniya_mobile/data/repositories/http_edu_repository.dart';
import 'package:liniya_mobile/data/models/role_models.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';

typedef _Handler = http.Response Function(http.Request req);

http.Response _json(Object body, [int status = 200, Map<String, String>? headers]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json; charset=utf-8', ...?headers},
    );

class _Harness {
  _Harness(this.handler) {
    repo = HttpEduRepository(
      baseUrl: 'http://api.test/',
      client: MockClient((req) async {
        requests.add(req);
        return handler(req);
      }),
      retryBaseDelay: Duration.zero,
      localeProvider: () => 'tg',
      timeout: const Duration(milliseconds: 200),
    );
  }

  final _Handler handler;
  final requests = <http.Request>[];
  late final HttpEduRepository repo;

  http.Request get last => requests.last;
  String get lastBody => last.body;
}

const _t = 'tok-123';

const _scheduleJson = {
  'group': {
    'id': 5,
    'name': 'Python-1',
    'course': 'Python',
    'branch': 'Центр',
    'schedule': 'Пн, Ср',
    'startTime': '14:00',
    'durationMin': 90,
    'teacher': 'Алиев',
  },
  'lessons': {
    'groupId': 5,
    'from': '2026-12-07',
    'to': '2026-12-20',
    'slots': [
      {
        'date': '2026-12-07',
        'weekday': 0,
        'startTime': '14:00',
        'status': 'conducted',
        'lessonId': 41,
        'adHoc': false,
        'stored': true
      },
      {
        'date': '2026-12-09',
        'weekday': 2,
        'startTime': '14:00',
        'status': 'planned',
        'lessonId': null,
        'adHoc': false,
        'stored': false
      },
    ],
  },
};

const _chargeJson = {
  'id': 900,
  'studentId': 11,
  'groupId': 5,
  'period': '2026-12',
  'base': 400,
  'discount': 0,
  'total': 400,
  'paid': 100,
  'outstanding': 300,
  'overdue': true,
  'source': 'auto',
  'note': '',
};

void _expectAuth(http.Request r, {bool idempotency = false}) {
  expect(r.headers['Authorization'], 'Bearer $_t');
  expect(r.headers['Accept-Language'], 'tg');
  expect(r.headers['Accept'], 'application/json');
  expect(r.headers['X-Request-Id'], isNotEmpty);
  if (idempotency) {
    expect(r.headers['Idempotency-Key'], isNotEmpty);
  } else {
    expect(r.headers.containsKey('Idempotency-Key'), isFalse);
  }
}

void main() {
  group('единый слой запросов', () {
    test('заголовки, базовый URL без /api/v1, X-Request-Id уникален', () async {
      final h = _Harness((_) => _json({'balance': 0, 'achievements': []}));
      await h.repo.listStudentPointHistory(centerId: 1, token: _t);
      await h.repo.listStudentPointHistory(centerId: 1, token: _t);
      expect(h.requests.first.url.toString(), 'http://api.test/me/points');
      _expectAuth(h.requests.first);
      expect(h.requests[0].headers['X-Request-Id'],
          isNot(h.requests[1].headers['X-Request-Id']));
    });

    test('ошибка {code,message,fields} и обёртка {error:{...}} → ApiException', () async {
      final flat = _Harness((_) => _json(
          {'code': 'VALIDATION', 'message': 'Плохо', 'fields': {'points': 'Минимум 1'}},
          400));
      await expectLater(
        flat.repo.listStudentPointHistory(centerId: 1, token: _t),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'VALIDATION')
            .having((e) => e.fields['points'], 'fields', 'Минимум 1')
            .having((e) => e.statusCode, 'status', 400)),
      );

      final wrapped = _Harness((_) => _json({
            'error': {
              'code': 'FORBIDDEN',
              'message': 'Нет доступа',
              'requestId': 'rid-body'
            }
          }, 403));
      await expectLater(
        wrapped.repo.listStudentPointHistory(centerId: 1, token: _t),
        throwsA(isA<ApiException>().having((e) => e.requestId, 'requestId', 'rid-body')),
      );
    });

    test('requestId берётся из заголовка ответа, если его нет в теле', () async {
      final h = _Harness((_) => _json(
          {'code': 'VALIDATION', 'message': 'x'}, 400, {'x-request-id': 'rid-hdr'}));
      await expectLater(
        h.repo.listStudentPointHistory(centerId: 1, token: _t),
        throwsA(isA<ApiException>().having((e) => e.requestId, 'requestId', 'rid-hdr')),
      );
    });

    test('не-JSON ошибка → HTTP_<код>, мусор в 2xx → BAD_RESPONSE', () async {
      await expectLater(
        HttpEduRepository(
          baseUrl: 'http://x',
          client: MockClient((_) async => http.Response('<html>', 400)),
        ).listStudentPointHistory(centerId: 1, token: _t),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'HTTP_400')),
      );
      await expectLater(
        HttpEduRepository(
          baseUrl: 'http://x',
          client: MockClient((_) async => http.Response('<html>', 200)),
        ).listStudentPointHistory(centerId: 1, token: _t),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE')),
      );
    });

    test('GET повторяется на 5xx и сетевой ошибке (макс. 2 повтора)', () async {
      var n = 0;
      final h = _Harness((_) {
        n++;
        if (n == 1) return _json({'code': 'INTERNAL', 'message': 'x'}, 500);
        if (n == 2) throw http.ClientException('reset');
        return _json({'balance': 5, 'achievements': []});
      });
      await h.repo.listStudentPointHistory(centerId: 1, token: _t);
      expect(h.requests.length, 3);

      var m = 0;
      final dead = _Harness((_) {
        m++;
        return _json({'code': 'INTERNAL', 'message': 'x'}, 503);
      });
      await expectLater(
        dead.repo.listStudentPointHistory(centerId: 1, token: _t),
        throwsA(isA<ApiException>()),
      );
      expect(m, 3);
    });

    test('GET не повторяется на 4xx, POST/PUT не повторяются никогда', () async {
      final h4 = _Harness((_) => _json({'code': 'NOT_FOUND', 'message': 'x'}, 404));
      await expectLater(
          h4.repo.listStudentPointHistory(centerId: 1, token: _t), throwsA(isA<ApiException>()));
      expect(h4.requests.length, 1);

      final hp = _Harness((_) => _json({'code': 'INTERNAL', 'message': 'x'}, 500));
      await expectLater(
        hp.repo.grantPoints(
            centerId: 1, groupId: 2, studentId: 3, amount: 5, reason: 'hello', token: _t),
        throwsA(isA<ApiException>()),
      );
      expect(hp.requests.length, 1);
    });

    test('таймаут → TimeoutException; параллельные одинаковые GET делят запрос', () async {
      final slow = _Harness((_) => throw TimeoutException('x'));
      await expectLater(
        slow.repo.listStudentPointHistory(centerId: 1, token: _t),
        throwsA(isA<TimeoutException>()),
      );

      final h = _Harness((_) => _json({'balance': 1, 'achievements': []}));
      await Future.wait([
        h.repo.listStudentPointHistory(centerId: 1, token: _t),
        h.repo.listStudentPointHistory(centerId: 1, token: _t),
      ]);
      expect(h.requests.length, 1);
    });

    test('formatUserError: NOT_AVAILABLE локализован, requestId у серверных ошибок', () {
      final ru = AppStrings(AppLocale.ru);
      final tg = AppStrings(AppLocale.tg);
      final na = ApiException.notAvailable('чат');
      expect(formatUserError(na, ru), ru.featureNotAvailable);
      expect(formatUserError(na, tg), tg.featureNotAvailable);
      expect(ru.featureNotAvailable, isNot(tg.featureNotAvailable));
      const e500 = ApiException(
          code: 'INTERNAL', message: 'Сбой', statusCode: 500, requestId: 'rid-9');
      expect(formatUserError(e500, ru), contains('rid-9'));
      const e400 = ApiException(
          code: 'VALIDATION', message: 'Поле', statusCode: 400, requestId: 'rid-9');
      expect(formatUserError(e400, ru), 'Поле');
    });
  });

  group('преподаватель: идемпотентные записи', () {
    test('PUT attendance: путь, ключ идемпотентности, тело', () async {
      final h = _Harness((_) => _json({
            'lesson': {'id': 10, 'groupId': 1, 'date': '2026-12-01', 'status': 'planned'},
            'students': [],
          }));
      await h.repo.setAttendance(
        centerId: 3,
        lessonId: 10,
        entries: const [],
        token: _t,
        idempotencyKey: 'fixed-key',
      );
      expect(h.last.method, 'PUT');
      expect(h.last.url.path, '/centers/3/lessons/10/attendance');
      expect(h.last.headers['Idempotency-Key'], 'fixed-key');
      expect(jsonDecode(h.lastBody), {'entries': []});
    });

    test('POST points: ключ генерируется, остаток читается', () async {
      final h = _Harness((_) => _json({'remaining': 42}));
      final left = await h.repo.grantPoints(
          centerId: 3, groupId: 2, studentId: 9, amount: 5, reason: 'hello', token: _t);
      expect(left, 42);
      expect(h.last.url.path, '/centers/3/groups/2/points');
      _expectAuth(h.last, idempotency: true);
      expect(jsonDecode(h.lastBody),
          {'studentId': 9, 'amount': 5, 'reason': 'hello'});
    });
  });

  group('ученик', () {
    test('GET /me/schedule → ScheduleEventItem', () async {
      final h = _Harness((_) => _json(_scheduleJson));
      final items = await h.repo.listStudentSchedule(centerId: 1, token: _t);
      expect(h.last.url.path, '/me/schedule');
      expect(h.last.url.queryParameters.keys, containsAll(['from', 'to']));
      _expectAuth(h.last);
      expect(items.length, 2);
      expect(items[0].id, 41);
      expect(items[0].status, 'conducted');
      expect(items[0].timeRange, '14:00–15:30');
      expect(items[0].weekdayShort, 'Пн');
      expect(items[0].dateLabel, '07.12');
      expect(items[0].groupName, 'Python-1');
      expect(items[0].teacherName, 'Алиев');
      expect(items[1].id, 20261209, reason: 'слот без урока получает id из даты');
      expect(items[1].status, 'planned');
    });

    test('GET /me/points → история баллов', () async {
      final h = _Harness((_) => _json({
            'balance': 120,
            'achievements': [
              {'amount': 10, 'reason': 'Активность', 'at': '2026-12-01T10:00:00Z'},
              {'amount': -5, 'reason': 'Списание', 'at': '2026-12-02T10:00:00Z'},
            ]
          }));
      final items = await h.repo.listStudentPointHistory(centerId: 1, token: _t);
      expect(h.last.url.path, '/me/points');
      expect(items.length, 2);
      expect(items[0].delta, 10);
      expect(items[0].reason, 'Активность');
      expect(items[1].delta, -5);
    });

    test('сводка: /me/points + /me/schedule + /me/charges, сомони → дирамы', () async {
      final h = _Harness((req) {
        switch (req.url.path) {
          case '/me/points':
            return _json({'balance': 77, 'achievements': []});
          case '/me/schedule':
            return _json(_scheduleJson);
          case '/me/charges':
            return _json([_chargeJson, {..._chargeJson, 'id': 901, 'outstanding': 50}]);
        }
        return _json({'code': 'NOT_FOUND', 'message': 'x'}, 404);
      });
      final d = await h.repo.loadStudentDashboard(centerId: 1, token: _t);
      expect(h.requests.map((r) => r.url.path).toSet(),
          {'/me/points', '/me/schedule', '/me/charges'});
      expect(d.coins, 77);
      expect(d.groupName, 'Python-1');
      expect(d.courseName, 'Python');
      expect(d.branchName, 'Центр');
      expect(d.monthlyDebtDirams, 35000, reason: '(300+50) сомони = 35000 дирам');
      expect(d.studentName, isEmpty);
      expect(d.recentGrades, isEmpty);
    });

    test('GET /me/materials → плоский список материалов программы', () async {
      final h = _Harness((_) => _json({
            'course': 'Python',
            'program': {
              'modules': [
                {
                  'id': 1,
                  'title': 'Основы',
                  'lessons': [
                    {
                      'id': 2,
                      'title': 'Переменные',
                      'materials': [
                        {'id': 3, 'type': 'pdf', 'name': 'Конспект', 'size': '1.2 MB'}
                      ]
                    }
                  ]
                }
              ]
            }
          }));
      final mats = await h.repo.listMyMaterials(centerId: 1, token: _t);
      expect(h.last.url.path, '/me/materials');
      expect(mats.single.id, 3);
      expect(mats.single.title, 'Конспект');
      expect(mats.single.kind, 'pdf');
      expect(mats.single.urlOrSize, '1.2 MB');
      expect(mats.single.lessonId, 2);
    });

    test('GET /me/tests и /me/tests/:tid → тест с вопросами без ключа', () async {
      final h = _Harness((req) {
        if (req.url.path == '/me/tests') {
          return _json([
            {
              'id': 7,
              'title': 'Тест 1',
              'questions': 2,
              'scorePct': 50,
              'submittedAt': '2026-12-01T10:00:00Z'
            },
            {'id': 8, 'title': 'Тест 2', 'questions': 1},
          ]);
        }
        final id = req.url.pathSegments.last;
        return _json({
          'id': int.parse(id),
          'title': 'T$id',
          'questions': [
            {'text': 'Q', 'options': ['a', 'b']}
          ],
        });
      });
      final tests = await h.repo.listMyTests(centerId: 1, token: _t);
      expect(h.requests.map((r) => r.url.path),
          containsAll(['/me/tests', '/me/tests/7', '/me/tests/8']));
      expect(tests.length, 2);
      expect(tests[0].questions.single.options, ['a', 'b']);
      expect(tests[0].questions.single.correct, -1);
      expect(tests[0].myScorePct, 50);
      expect(tests[0].mySubmittedAt, isNotNull);
      expect(tests[1].myScorePct, isNull);
    });

    test('POST /me/tests/:tid/submit', () async {
      final h = _Harness((_) => _json({
            'totalQuestions': 2,
            'correctAnswers': 1,
            'scorePct': 50,
            'earnedCoins': 3,
          }));
      final res = await h.repo
          .submitTestAttempt(centerId: 1, testId: 7, answers: [0, 1], token: _t);
      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/me/tests/7/submit');
      _expectAuth(h.last, idempotency: true);
      expect(jsonDecode(h.lastBody), {'answers': [0, 1]});
      expect(res.scorePct, 50);
      expect(res.earnedCoins, 3);
    });

    test('POST /me/charges/pay-points (ученик) → чек, сомони → дирамы', () async {
      final h = _Harness((_) => _json({
            'id': 5,
            'receiptNo': 'R-1',
            'studentId': 11,
            'purpose': 'Оплата 2026-12',
            'amount': 400,
            'discount': 20,
            'final': 380,
            'method': 'points',
            'status': 'paid',
            'createdAt': '2026-12-01T10:00:00Z',
          }));
      final r = await h.repo.payOwnChargeWithPoints(
          groupId: 5, period: '2026-12', points: 200, token: _t);
      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/me/charges/pay-points');
      _expectAuth(h.last, idempotency: true);
      expect(jsonDecode(h.lastBody),
          {'groupId': 5, 'period': '2026-12', 'points': 200});
      expect(r.receiptNumber, 'R-1');
      expect(r.originalAmountDirams, 40000);
      expect(r.pointsDiscountDirams, 2000);
      expect(r.paidAmountDirams, 38000);
    });

    test('POST /me/nps (ученик)', () async {
      final h = _Harness((_) => _json({'id': 1, 'stars': 5}));
      await h.repo.submitNps(
          centerId: 1, kind: 'monthly', stars: 5, comment: 'ok', role: 'student', token: _t);
      expect(h.last.method, 'POST');
      expect(h.last.url.path, '/me/nps');
      _expectAuth(h.last, idempotency: true);
      expect(jsonDecode(h.lastBody),
          {'kind': 'monthly', 'stars': 5, 'comment': 'ok'});
    });
  });

  group('родитель', () {
    const children = [
      {
        'studentId': 11,
        'name': 'Рустам',
        'status': 'active',
        'centerId': 3,
        'centerName': 'Центр',
        'group': {'id': 5, 'name': 'Python-1', 'course': 'Python'},
      },
    ];

    _Handler parentHandler() => (req) {
          switch (req.url.path) {
            case '/me/children':
              return _json(children);
            case '/me/children/11/finance':
              return _json({
                'coin': 30,
                'lessonsPaid': 4,
                'receipts': [
                  {
                    'id': 5,
                    'receiptNo': 'R-1',
                    'purpose': 'Оплата',
                    'amount': 400,
                    'discount': 0,
                    'final': 400,
                    'method': 'cash',
                    'lessons': 8,
                    'status': 'paid',
                    'createdAt': '2026-12-01T10:00:00Z'
                  }
                ]
              });
            case '/me/children/11/schedule':
              return _json(_scheduleJson);
            case '/me/children/11/charges':
              return _json([_chargeJson]);
            case '/me/children/11/pay-points':
              return _json({'id': 1});
          }
          return _json({'code': 'NOT_FOUND', 'message': req.url.path}, 404);
        };

    test('GET /me/children (+finance) → ParentChildSummary', () async {
      final h = _Harness(parentHandler());
      final list = await h.repo.listParentChildren(centerId: 3, token: _t);
      expect(h.requests.map((r) => r.url.path),
          containsAll(['/me/children', '/me/children/11/finance']));
      _expectAuth(h.requests.first);
      expect(list.single.id, 11);
      expect(list.single.name, 'Рустам');
      expect(list.single.groupName, 'Python-1');
      expect(list.single.coins, 30);
      expect(list.single.lessonsLeft, 4);
      expect(list.single.attendancePct, lessThan(0), reason: 'нет на сервере → неизвестно');
    });

    test('GET /me/children/:sid/schedule', () async {
      final h = _Harness(parentHandler());
      final items =
          await h.repo.listChildSchedule(centerId: 3, childId: 11, token: _t);
      expect(h.last.url.path, '/me/children/11/schedule');
      _expectAuth(h.last);
      expect(items.length, 2);
      expect(items.first.groupName, 'Python-1');
    });

    test('GET /me/children/:sid/charges → счета', () async {
      final h = _Harness(parentHandler());
      final inv = await h.repo.listParentInvoices(centerId: 3, token: _t);
      expect(h.requests.map((r) => r.url.path),
          containsAll(['/me/children', '/me/children/11/charges']));
      expect(inv.single.id, 900);
      expect(inv.single.childId, 11);
      expect(inv.single.childName, 'Рустам');
      expect(inv.single.amountDirams, 30000, reason: 'остаток 300 сомони');
      expect(inv.single.paid, isFalse);
      expect(inv.single.overdue, isTrue);
      expect(inv.single.title, 'Python-1 · 2026-12');
    });

    test('GET /me/children/:sid/finance → чеки', () async {
      final h = _Harness(parentHandler());
      final receipts = await h.repo.listParentReceipts(centerId: 3, token: _t);
      expect(receipts.single.receiptNumber, 'R-1');
      expect(receipts.single.paidAmountDirams, 40000);
      expect(receipts.single.childName, 'Рустам');
      expect(receipts.single.centerName, 'Центр');
    });

    test('POST /me/children/:sid/pay-points: ребёнок, группа и период из счёта', () async {
      final h = _Harness(parentHandler());
      await h.repo.listParentInvoices(centerId: 3, token: _t);
      final paid = await h.repo.payParentInvoice(
        centerId: 3,
        invoiceId: 900,
        token: _t,
        method: ParentPaymentMethod.bankTransfer,
        pointsToUse: 150,
      );
      final post = h.requests.firstWhere((r) => r.method == 'POST');
      expect(post.url.path, '/me/children/11/pay-points');
      _expectAuth(post, idempotency: true);
      expect(jsonDecode(post.body), {'groupId': 5, 'period': '2026-12', 'points': 150});
      expect(paid.id, 900);
      expect(paid.pointsUsed, 150);
    });

    test('оплата без баллов (карта/касса) → NOT_AVAILABLE без запроса', () async {
      final h = _Harness(parentHandler());
      await expectLater(
        h.repo.payParentInvoice(centerId: 3, invoiceId: 900, token: _t),
        throwsA(isA<ApiException>().having((e) => e.isNotAvailable, 'na', isTrue)),
      );
      expect(h.requests, isEmpty);
    });

    test('POST /me/children/:sid/nps (родитель) и проверка childId', () async {
      final h = _Harness((_) => _json({'id': 1}));
      await h.repo.submitNps(
          centerId: 3,
          kind: 'trial',
          stars: 4,
          childId: 11,
          role: 'parent',
          token: _t);
      expect(h.last.url.path, '/me/children/11/nps');
      _expectAuth(h.last, idempotency: true);
      expect(jsonDecode(h.lastBody), {'kind': 'trial', 'stars': 4, 'comment': ''});

      await expectLater(
        h.repo.submitNps(
            centerId: 3, kind: 'trial', stars: 4, role: 'parent', token: _t),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION')),
      );
    });

    test('ошибка доступа родителя к чужому ребёнку маппится в ApiException', () async {
      final h = _Harness((_) => _json(
          {'code': 'FORBIDDEN', 'message': 'Нет доступа к ребёнку'}, 403));
      await expectLater(
        h.repo.listChildSchedule(centerId: 3, childId: 99, token: _t),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'FORBIDDEN')
            .having((e) => e.statusCode, 'status', 403)),
      );
    });
  });

  group('уведомления', () {
    test('GET /me/notifications → AppNotification', () async {
      final h = _Harness((_) => _json([
            {
              'id': 1,
              'channel': 'push',
              'template': 'payment.accepted',
              'lang': 'ru',
              'body': 'Платёж принят: 400 сомони.',
              'status': 'sent',
              'eventKey': 'k',
              'createdAt': '2026-12-01T10:00:00Z',
            },
            {
              'id': 2,
              'channel': 'push',
              'template': 'charge.overdue',
              'lang': 'tg',
              'body': 'Қарз',
              'status': 'pending',
              'eventKey': 'k2',
              'createdAt': '2026-12-02T10:00:00Z',
            },
          ]));
      final list = await h.repo
          .listNotifications(centerId: 1, role: 'student', token: _t);
      expect(h.last.url.path, '/me/notifications');
      _expectAuth(h.last);
      expect(list.length, 2);
      expect(list[0].kind, 'payment');
      expect(list[0].title, 'Платёж принят');
      expect(list[0].body, contains('400'));
      expect(list[0].read, isFalse);
      expect(list[1].title, 'Пардохт гузашт');
    });

    test('403 на уведомлениях даёт пустой список, 500 — ошибку', () async {
      final forbidden = _Harness((_) => _json({'code': 'FORBIDDEN', 'message': 'x'}, 403));
      expect(
          await forbidden.repo
              .listNotifications(centerId: 1, role: 'teacher', token: _t),
          isEmpty);
      final broken = _Harness((_) => _json({'code': 'INTERNAL', 'message': 'x'}, 500));
      await expectLater(
        broken.repo.listNotifications(centerId: 1, role: 'teacher', token: _t),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('функции без эндпоинтов', () {
    test('в API-режиме бросают NOT_AVAILABLE и не ходят в сеть', () async {
      final h = _Harness((_) => _json({}));
      Future<void> na(Future<Object?> f) => expectLater(
          f, throwsA(isA<ApiException>().having((e) => e.isNotAvailable, 'na', isTrue)));
      await na(h.repo.redeemReward(centerId: 1, rewardId: 1, token: _t));
      await na(h.repo.toggleStoryReaction(centerId: 1, storyId: 1, token: _t));
      await na(h.repo.checkInStudentByQr(centerId: 1, qrToken: 'x', token: _t));
      await na(h.repo.updateTrialLeadStatus(
          centerId: 1, leadId: 1, status: 'new', token: _t));
      await na(h.repo.resolveCenterIncident(centerId: 1, incidentId: 1, token: _t));
      await na(h.repo.submitAbsenceNotice(
          centerId: 1, childId: 1, dateLabel: 'x', reason: 'y', token: _t));
      expect(h.requests, isEmpty);
    });
  });
}
