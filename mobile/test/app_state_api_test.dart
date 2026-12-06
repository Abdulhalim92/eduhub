import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:liniya_mobile/core/outbox/outbox.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/repositories/http_edu_repository.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json'},
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('кабинет ученика поверх HTTP: сводка, тесты с результатом, имя из сессии', () async {
    final paths = <String>[];
    final repo = HttpEduRepository(
      baseUrl: 'http://api.test',
      retryBaseDelay: Duration.zero,
      client: MockClient((req) async {
        paths.add(req.url.path);
        switch (req.url.path) {
          case '/me/points':
            return _json({'balance': 15, 'achievements': []});
          case '/me/schedule':
            return _json({'group': null, 'lessons': {'slots': []}});
          case '/me/charges':
            return _json([]);
          case '/me/materials':
            return _json({'course': '', 'program': {'modules': []}});
          case '/me/tests':
            return _json([
              {'id': 1, 'title': 'T', 'questions': 4, 'scorePct': 75},
            ]);
          case '/me/tests/1':
            return _json({
              'id': 1,
              'title': 'T',
              'questions': [
                for (var i = 0; i < 4; i++) {'text': 'Q$i', 'options': ['a', 'b']}
              ],
            });
          case '/me/notifications':
            return _json([]);
        }
        return _json({'code': 'NOT_FOUND', 'message': req.url.path}, 404);
      }),
    );
    final state = AppState(
      initialRepository: repo,
      initialMode: DataMode.api,
      preferences: AppPreferences(sessionStore: MemorySessionStore()),
      outbox: Outbox(store: MemoryOutboxStore()),
    );
    state.debugSetSession(const MobileSession(
      accountId: 1,
      phone: '+992',
      name: 'Рустам',
      tenantId: 3,
      tenantName: 'Центр',
      role: 'student',
      studentId: 11,
      token: 'tok',
      refreshToken: '',
    ));

    await state.refreshStudentWorkspace();

    expect(state.roleDataError, isNull);
    expect(state.studentDashboard?.coins, 15);
    expect(state.studentDashboard?.studentName, 'Рустам');
    expect(state.tests.single.questions.length, 4);
    final result = state.testResultFor(1);
    expect(result?.scorePct, 75);
    expect(result?.correctAnswers, 3);
    expect(paths.where((p) => p == '/me/points').length, greaterThanOrEqualTo(1));
  });
}
