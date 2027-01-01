import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../cubit/settings_state.dart';

abstract interface class PreferencesRepository {
  Future<SettingsState?> load();

  /// Replaces what is stored. Throws when that could not be read: it may
  /// hold progress the caller does not know about.
  Future<void> save(SettingsState settings);
}

class LocalPreferencesRepository implements PreferencesRepository {
  final SharedPreferencesAsync _preferences;

  LocalPreferencesRepository([SharedPreferencesAsync? preferences])
    : _preferences = preferences ?? SharedPreferencesAsync();

  static const _key = 'matriks.preferences.v1';

  /// Holds a stored value this version cannot read, such as one written by a
  /// newer version, so that the next save does not destroy it.
  static const _unreadableKey = 'matriks.preferences.unreadable';

  /// The last read, or setting an unreadable value aside, did not succeed.
  bool _readFailed = false;

  @override
  Future<SettingsState?> load() async {
    _readFailed = true;
    final settings = await _read();
    _readFailed = false;
    return settings;
  }

  Future<SettingsState?> _read() async {
    final raw = await _preferences.getString(_key);
    if (raw == null) return null;
    try {
      return SettingsState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object catch (error) {
      if (error is! FormatException && error is! TypeError) rethrow;
      await _preferences.setString(_unreadableKey, raw);
      return null;
    }
  }

  @override
  Future<void> save(SettingsState settings) async {
    if (_readFailed) throw StateError('The stored preferences are unread');
    await _preferences.setString(_key, jsonEncode(settings.toJson()));
  }
}
