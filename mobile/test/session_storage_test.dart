import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ThrowingStore implements SessionStore {
  @override
  Future<String?> read() async => throw Exception('no platform channel');
  @override
  Future<void> write(String value) async => throw Exception('no platform channel');
  @override
  Future<void> delete() async => throw Exception('no platform channel');
}

const _session = MobileSession(
  accountId: 7,
  phone: '+992900000000',
  name: 'Teacher',
  tenantId: 3,
  tenantName: 'Center',
  role: 'teacher',
  token: 'tok-secret',
  refreshToken: 'ref-secret',
);

void main() {
  const legacyKey = 'liniya_session_json';

  test('сессия пишется в защищённое хранилище, а не в SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    final store = MemorySessionStore();
    final prefs = AppPreferences(sessionStore: store);

    await prefs.saveSession(_session);

    expect(await store.read(), contains('tok-secret'));
    final sp = await SharedPreferences.getInstance();
    expect(sp.getString(legacyKey), isNull);
    expect((await prefs.loadSession())?.token, 'tok-secret');

    await prefs.saveSession(null);
    expect(await store.read(), isNull);
    expect(await prefs.loadSession(), isNull);
  });

  test('миграция: открытая сессия переносится и старый ключ удаляется', () async {
    final legacyJson = _legacyJson();
    SharedPreferences.setMockInitialValues({legacyKey: legacyJson});
    final store = MemorySessionStore();
    final prefs = AppPreferences(sessionStore: store);

    final loaded = await prefs.loadSession();

    expect(loaded?.token, 'tok-secret');
    expect(await store.read(), legacyJson);
    final sp = await SharedPreferences.getInstance();
    expect(sp.containsKey(legacyKey), isFalse);
  });

  test('сбой защищённого хранилища: нет сессии, без падения, plaintext стёрт', () async {
    SharedPreferences.setMockInitialValues({legacyKey: _legacyJson()});
    final prefs = AppPreferences(sessionStore: _ThrowingStore());

    expect(await prefs.loadSession(), isNull);
    final sp = await SharedPreferences.getInstance();
    expect(sp.containsKey(legacyKey), isFalse);

    await prefs.saveSession(_session); // не бросает
    await prefs.saveSession(null);
    expect(await prefs.loadSession(), isNull);
  });

  test('повреждённый JSON в хранилище трактуется как отсутствие сессии', () async {
    SharedPreferences.setMockInitialValues({});
    final store = MemorySessionStore();
    await store.write('{not json');
    final prefs = AppPreferences(sessionStore: store);
    expect(await prefs.loadSession(), isNull);
  });
}

String _legacyJson() =>
    '{"accountId":7,"phone":"+992900000000","name":"Teacher","tenantId":3,'
    '"tenantName":"Center","role":"teacher","token":"tok-secret",'
    '"refreshToken":"ref-secret","memberships":[],"mustChangePassword":false}';
