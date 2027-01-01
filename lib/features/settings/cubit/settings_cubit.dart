import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/preferences_repository.dart';
import 'settings_state.dart';

class SettingsCubit extends Cubit<SettingsState> {
  final PreferencesRepository? repository;
  Future<void> _pending = Future.value();
  int _revision = 0;
  bool _restoring = false;

  /// The state the learner's changes are made on while the stored
  /// preferences are still unknown: during a slow load and after a failed one.
  SettingsState? _unread;
  bool _settingsReset = false;
  bool _progressReset = false;

  /// The finished topics this instance last read or wrote. What the store
  /// holds beyond them was finished in another tab or window.
  Set<String> _storedTopics;
  SettingsCubit({
    this.repository,
    SettingsState initial = const SettingsState(),
  }) : _storedTopics = initial.completedTopics,
       super(initial);

  /// Reads the saved preferences. Changes made while a slow store answers
  /// are kept on top of what it holds, and are written only afterwards: the
  /// defaults they were made on would overwrite the saved progress. After a
  /// failed read the next write reads again first, for the same reason.
  Future<void> restore() async {
    final repository = this.repository;
    if (repository == null) return;
    final revision = _revision;
    _unread = state;
    SettingsState? saved;
    var failed = false;
    _restoring = true;
    try {
      saved = await repository.load();
    } catch (_) {
      failed = true;
    }
    _restoring = false;
    if (isClosed) return;
    if (failed) {
      emit(state.copyWith(storageError: true));
    } else {
      emit(_onto(saved, state));
      _markRead(saved);
    }
    if (revision != _revision) update(state);
  }

  /// [settings] with everything the learner has not changed taken from
  /// [stored]. A reset is a change even where it lands on the default.
  SettingsState _onto(SettingsState? stored, SettingsState settings) {
    final before = _unread;
    if (stored == null || before == null) return settings;
    var base = stored;
    if (_settingsReset) {
      base = SettingsState(
        lastTopic: base.lastTopic,
        completedTopics: base.completedTopics,
      );
    }
    if (_progressReset) {
      base = base.copyWith(lastTopic: () => null, completedTopics: const {});
    }
    return settings.changesSince(before, onto: base);
  }

  void _markRead(SettingsState? stored) {
    _unread = null;
    _settingsReset = false;
    _progressReset = false;
    _storedTopics = stored?.completedTopics ?? const {};
  }

  /// [settings] with the topics finished, or reset, in another tab since
  /// this instance last read or wrote the store.
  SettingsState _withOtherTabs(SettingsState stored, SettingsState settings) =>
      settings.copyWith(
        completedTopics: settings.completedTopics
            .union(stored.completedTopics.difference(_storedTopics))
            .difference(_storedTopics.difference(stored.completedTopics)),
      );

  /// Brings what the store holds into [settings] and the current state, and
  /// returns what to write. An unreadable store leaves both as they are.
  Future<SettingsState> _merged(SettingsState settings) async {
    final SettingsState? stored;
    try {
      stored = await repository!.load();
    } catch (_) {
      return settings;
    }
    final SettingsState Function(SettingsState) merge;
    if (_unread != null) {
      final changes = _onto;
      merge = (s) => changes(stored, s);
    } else if (stored != null) {
      merge = (s) => _withOtherTabs(stored!, s);
    } else {
      return settings;
    }
    final result = merge(settings);
    if (!isClosed) emit(merge(state));
    if (_unread != null) _markRead(stored);
    return result;
  }

  void update(SettingsState settings) {
    final revision = ++_revision;
    emit(settings);
    if (repository == null || _restoring) return;
    // Serialize writes: a slow older write must never overwrite a newer setting.
    _pending = _pending.then((_) async {
      try {
        final merged = await _merged(settings);
        await repository!.save(merged);
        _storedTopics = merged.completedTopics;
        if (!isClosed && revision == _revision) {
          emit(state.copyWith(storageError: false));
        }
      } catch (_) {
        if (!isClosed && revision == _revision) {
          emit(state.copyWith(storageError: true));
        }
      }
    });
  }

  Future<void> get flushed => _pending;

  /// Restores display and playback defaults. The learner's progress is not
  /// a display preference and survives; [resetProgress] clears it.
  void reset() {
    _settingsReset = _unread != null;
    update(
      SettingsState(
        lastTopic: state.lastTopic,
        completedTopics: state.completedTopics,
      ),
    );
  }

  void openTopic(String name) {
    if (state.lastTopic != name) update(state.copyWith(lastTopic: () => name));
  }

  void completeTopic(String name) {
    if (state.completedTopics.contains(name)) return;
    update(state.copyWith(completedTopics: {...state.completedTopics, name}));
  }

  void resetProgress() {
    _progressReset = _unread != null;
    update(state.copyWith(lastTopic: () => null, completedTopics: const {}));
  }

  void toggleTheme({Brightness? currentBrightness}) {
    final dark =
        state.themeMode == ThemeMode.dark ||
        (state.themeMode == ThemeMode.system &&
            currentBrightness == Brightness.dark);
    setThemeMode(dark ? ThemeMode.light : ThemeMode.dark);
  }

  void setThemeMode(ThemeMode mode, {bool? chalkboard}) =>
      update(state.copyWith(themeMode: mode, chalkboard: chalkboard));
  void setLocale(Locale? locale) {
    if (locale != null &&
        !SettingsState.languages.contains(locale.languageCode)) {
      return;
    }
    update(state.copyWith(locale: () => locale));
  }

  void toggleDecimalView() =>
      update(state.copyWith(isDecimalView: !state.isDecimalView));
  void setDefaultSpeed(double speed) {
    if (!speed.isFinite || speed <= 0) return;
    update(state.copyWith(defaultPlaybackSpeed: speed.clamp(.25, 4)));
  }

  bool setShortcut(PlayerAction action, LogicalKeyboardKey key) {
    if (!SettingsState.isAssignableKey(key) ||
        state.shortcuts.entries.any(
          (e) => e.key != action && e.value == key.keyId,
        )) {
      return false;
    }
    update(state.copyWith(shortcuts: {...state.shortcuts, action: key.keyId}));
    return true;
  }
}
