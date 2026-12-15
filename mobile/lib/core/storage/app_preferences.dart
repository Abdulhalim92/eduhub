import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/auth_models.dart';
import '../../data/models/profile_models.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../notifications/teacher_notification_prefs.dart';
import 'session_store.dart';

/// Безопасное локальное хранилище настроек, сессии и локальных отметок (SharedPreferences).
/// Устойчиво работает в unit/widget-тестах при отсутствии платформенного канала.
class AppPreferences {
  AppPreferences({SessionStore? sessionStore})
      : _sessionStore = sessionStore ?? sessionStoreFactory();

  /// Фабрика хранилища по умолчанию. Виджет-тесты подменяют её на MemorySessionStore:
  /// вызов неподменённого платформенного канала в testWidgets не завершается никогда.
  static SessionStore Function() sessionStoreFactory = SecureSessionStore.new;

  /// Сессия (токены) хранится только в защищённом хранилище, не в SharedPreferences.
  final SessionStore _sessionStore;

  static const _kLocale = 'liniya_locale';
  static const _kThemeMode = 'liniya_theme_mode';
  static const _kDataMode = 'liniya_data_mode';
  static const _kBaseUrl = 'liniya_base_url';
  /// Прежний ключ открытого хранения сессии: читается только для миграции и удаляется.
  static const _kLegacySession = 'liniya_session_json';
  static const _kDoneHwIds = 'liniya_done_hw_ids';
  static const _kReadMaterialIds = 'liniya_read_material_ids';
  static const _kLessonDraftPrefix = 'liniya_journal_draft_';
  static const _kProfilePrefix = 'liniya_profile_';
  static const _kPayoutPrefix = 'liniya_payout_method_';
  static const _kTeacherNotifPrefix = 'liniya_teacher_notif_';
  static const _kStudentBonusXpPrefix = 'liniya_student_bonus_xp_';

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveLocale(AppLocale locale) async {
    final p = await _prefs();
    await p?.setString(_kLocale, locale.code);
  }

  Future<AppLocale?> loadLocale() async {
    final p = await _prefs();
    final code = p?.getString(_kLocale);
    if (code == 'tg') return AppLocale.tg;
    if (code == 'ru') return AppLocale.ru;
    return null;
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final p = await _prefs();
    await p?.setString(_kThemeMode, mode.name);
  }

  Future<ThemeMode?> loadThemeMode() async {
    final p = await _prefs();
    final raw = p?.getString(_kThemeMode);
    for (final m in ThemeMode.values) {
      if (m.name == raw) return m;
    }
    return null;
  }

  Future<void> saveDataConfig(DataMode mode, String baseUrl) async {
    final p = await _prefs();
    await p?.setString(_kDataMode, mode.name);
    await p?.setString(_kBaseUrl, baseUrl);
  }

  Future<({DataMode? mode, String? baseUrl})> loadDataConfig() async {
    final p = await _prefs();
    final rawMode = p?.getString(_kDataMode);
    DataMode? mode;
    if (rawMode == DataMode.api.name) mode = DataMode.api;
    if (rawMode == DataMode.mock.name) mode = DataMode.mock;
    return (mode: mode, baseUrl: p?.getString(_kBaseUrl));
  }

  Future<void> saveSession(MobileSession? session) async {
    try {
      if (session == null) {
        await _sessionStore.delete();
      } else {
        await _sessionStore.write(jsonEncode(session.toJson()));
      }
    } catch (_) {
      // Хранилище недоступно (web, тесты): сессия живёт только в памяти.
    }
    // Старая открытая копия не должна переживать ни вход, ни выход.
    final p = await _prefs();
    await p?.remove(_kLegacySession);
  }

  /// Читает сессию из защищённого хранилища; при наличии открытой копии
  /// переносит её туда и удаляет старый ключ. Любой сбой хранилища — «сессии нет».
  Future<MobileSession?> loadSession() async {
    String? raw;
    try {
      raw = await _sessionStore.read();
    } catch (_) {
      raw = null;
    }
    if (raw != null && raw.isNotEmpty) {
      return _decodeSession(raw);
    }
    return _migrateLegacySession();
  }

  Future<MobileSession?> _migrateLegacySession() async {
    final p = await _prefs();
    final legacy = p?.getString(_kLegacySession);
    if (p == null || legacy == null) return null;
    // Открытую копию удаляем в любом случае: хранить токены в plaintext нельзя.
    await p.remove(_kLegacySession);
    if (legacy.isEmpty) return null;
    final session = _decodeSession(legacy);
    if (session == null) return null;
    try {
      await _sessionStore.write(legacy);
    } catch (_) {
      return null;
    }
    return session;
  }

  MobileSession? _decodeSession(String raw) {
    try {
      return MobileSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<Set<int>> loadIntSet(String key) async {
    final p = await _prefs();
    final list = p?.getStringList(key) ?? const [];
    return list.map(int.tryParse).whereType<int>().toSet();
  }

  Future<void> saveIntSet(String key, Set<int> values) async {
    final p = await _prefs();
    await p?.setStringList(key, values.map((e) => e.toString()).toList());
  }

  Future<Set<int>> loadDoneHomeworkIds() => loadIntSet(_kDoneHwIds);
  Future<void> saveDoneHomeworkIds(Set<int> ids) =>
      saveIntSet(_kDoneHwIds, ids);

  Future<Set<int>> loadReadMaterialIds() => loadIntSet(_kReadMaterialIds);
  Future<void> saveReadMaterialIds(Set<int> ids) =>
      saveIntSet(_kReadMaterialIds, ids);

  Future<void> saveJournalDraft(
    int lessonId,
    List<Map<String, dynamic>> entriesJson,
  ) async {
    final p = await _prefs();
    await p?.setString('$_kLessonDraftPrefix$lessonId', jsonEncode(entriesJson));
  }

  Future<List<Map<String, dynamic>>?> loadJournalDraft(int lessonId) async {
    final p = await _prefs();
    final raw = p?.getString('$_kLessonDraftPrefix$lessonId');
    if (raw == null || raw.isEmpty) return null;
    try {
      final list = jsonDecode(raw) as List;
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> clearJournalDraft(int lessonId) async {
    final p = await _prefs();
    await p?.remove('$_kLessonDraftPrefix$lessonId');
  }

  /// Локальный профиль хранится по аккаунту: у разных аккаунтов на одном
  /// устройстве профили не пересекаются.
  Future<void> saveProfile(int accountId, UserProfile profile) async {
    final p = await _prefs();
    await p?.setString('$_kProfilePrefix$accountId', profile.encode());
  }

  Future<UserProfile?> loadProfile(int accountId) async {
    final p = await _prefs();
    final raw = p?.getString('$_kProfilePrefix$accountId');
    if (raw == null || raw.isEmpty) return null;
    return UserProfile.decode(raw);
  }

  /// Способ выплаты зарплаты преподавателя — локально по аккаунту.
  Future<void> savePayoutMethod(int accountId, TeacherPayoutMethod method) async {
    final p = await _prefs();
    await p?.setString(
        '$_kPayoutPrefix$accountId', jsonEncode(method.toJson()));
  }

  Future<TeacherPayoutMethod?> loadPayoutMethod(int accountId) async {
    final p = await _prefs();
    final raw = p?.getString('$_kPayoutPrefix$accountId');
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) return TeacherPayoutMethod.fromJson(map);
    } catch (_) {
      // Повреждённое значение — вернём null (способ по умолчанию).
    }
    return null;
  }

  /// Настройки уведомлений преподавателя — локально по аккаунту.
  Future<void> saveTeacherNotificationPrefs(
      int accountId, TeacherNotificationPrefs prefs) async {
    final p = await _prefs();
    await p?.setString(
        '$_kTeacherNotifPrefix$accountId', jsonEncode(prefs.toJson()));
  }

  Future<TeacherNotificationPrefs> loadTeacherNotificationPrefs(
      int accountId) async {
    final p = await _prefs();
    final raw = p?.getString('$_kTeacherNotifPrefix$accountId');
    if (raw == null || raw.isEmpty) return const TeacherNotificationPrefs();
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) {
        return TeacherNotificationPrefs.fromJson(map);
      }
    } catch (_) {
      // Повреждённое значение — настройки по умолчанию.
    }
    return const TeacherNotificationPrefs();
  }

  /// Локально начисленные XP ученика (квизы, материалы, домашние задания).
  Future<void> saveStudentBonusXp(int accountId, int xp) async {
    final p = await _prefs();
    await p?.setInt('$_kStudentBonusXpPrefix$accountId', xp);
  }

  Future<int> loadStudentBonusXp(int accountId) async {
    final p = await _prefs();
    return p?.getInt('$_kStudentBonusXpPrefix$accountId') ?? 0;
  }
}
