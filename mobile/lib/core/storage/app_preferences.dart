import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/auth_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Безопасное локальное хранилище настроек, сессии и локальных отметок (SharedPreferences).
/// Устойчиво работает в unit/widget-тестах при отсутствии платформенного канала.
class AppPreferences {
  static const _kLocale = 'liniya_locale';
  static const _kThemeMode = 'liniya_theme_mode';
  static const _kDataMode = 'liniya_data_mode';
  static const _kBaseUrl = 'liniya_base_url';
  static const _kSession = 'liniya_session_json';
  static const _kDoneHwIds = 'liniya_done_hw_ids';
  static const _kReadMaterialIds = 'liniya_read_material_ids';
  static const _kLessonDraftPrefix = 'liniya_journal_draft_';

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
    final p = await _prefs();
    if (p == null) return;
    if (session == null) {
      await p.remove(_kSession);
    } else {
      await p.setString(_kSession, jsonEncode(session.toJson()));
    }
  }

  Future<MobileSession?> loadSession() async {
    final p = await _prefs();
    final raw = p?.getString(_kSession);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return MobileSession.fromJson(map);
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
}
