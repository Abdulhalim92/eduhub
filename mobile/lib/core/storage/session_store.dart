import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Абстракция защищённого хранилища сессии (токены доступа и обновления).
/// В продакшене — Keychain / Keystore, в тестах — подмена без платформенных каналов.
abstract class SessionStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

/// Реализация поверх flutter_secure_storage (iOS Keychain, Android Keystore).
class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  static const _key = 'liniya_session_json';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);

  @override
  Future<void> delete() => _storage.delete(key: _key);
}

/// Хранилище в памяти: для тестов и как безопасная подмена, когда платформа недоступна.
class MemorySessionStore implements SessionStore {
  String? _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async => _value = value;

  @override
  Future<void> delete() async => _value = null;
}
