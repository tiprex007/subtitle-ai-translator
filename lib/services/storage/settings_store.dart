import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/app_settings.dart';
import '../../models/glossary.dart';

/// Persists app settings and the glossary via shared_preferences.
class SettingsStore {
  SettingsStore({SharedPreferences? prefs}) : _prefs = prefs;

  SharedPreferences? _prefs;

  static const _settingsKey = 'app_settings_v1';
  static const _glossaryKey = 'glossary_v1';

  Future<void> _ensure() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  Future<AppSettings> loadSettings() async {
    await _ensure();
    final raw = _prefs!.getString(_settingsKey);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _ensure();
    await _prefs!.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  Future<Glossary> loadGlossary() async {
    await _ensure();
    final raw = _prefs!.getString(_glossaryKey);
    if (raw == null) return const Glossary();
    try {
      return Glossary.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const Glossary();
    }
  }

  Future<void> saveGlossary(Glossary glossary) async {
    await _ensure();
    await _prefs!.setString(_glossaryKey, jsonEncode(glossary.toJson()));
  }
}
