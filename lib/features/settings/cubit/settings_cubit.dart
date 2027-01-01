import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/preferences_repository.dart';
import '../data/store_lock.dart';
import 'settings_state.dart';

class SettingsCubit extends Cubit<SettingsState> {
  final PreferencesRepository? repository;
  Future<void> _pending = Future.value();
  int _revision = 0;
  bool _restoring = false;

  /// What the store held when this instance last read or wrote it, or the
  /// state it started with while that is unknown. What differs between it and
  /// [state] are the changes still to be written.
  SettingsState _stored;

  /// A reset is a change even where it lands on the value it started from.
  bool _settingsReset = false;
  bool _progressReset = false;

  /// What the learner opened and finished since the last write. It counts
  /// even where [state] already showed it: another tab may have cleared it.
  bool _opened = false;
  final Set<String> _finished = {};
  SettingsCubit({
    this.repository,
    SettingsState initial = const SettingsState(),
  }) : _stored = initial,
       super(initial);

  /// Reads the saved preferences. Changes made while a slow store answers
  /// are kept on top of what it holds, and are written only afterwards: the
  /// defaults they were made on would overwrite the saved progress.
  Future<void> restore() async {
    final repository = this.repository;
    if (repository == null) return;
    final revision = _revision;
    _restoring = true;
    var failed = false;
    try {
      _rebase(await repository.load());
    } catch (_) {
      failed = true;
    }
    _restoring = false;
    if (isClosed) return;
    if (failed) emit(state.copyWith(storageError: true));
    if (revision != _revision) update(state);
  }

  /// Puts the learner's changes on top of [stored], what the store holds
  /// now, and returns the result, which becomes the current state. Saving
  /// anything older would undo what another tab, or an earlier visit this
  /// instance could not read, has saved.
  SettingsState _rebase(SettingsState? stored) {
    final now = state;
    var next = stored == null ? now : now.changesSince(_stored, onto: stored);
    if (_settingsReset) {
      next = now.copyWith(
        lastTopic: () => next.lastTopic,
        completedTopics: next.completedTopics,
      );
    }
    if (_progressReset) {
      next = next.copyWith(
        lastTopic: () => now.lastTopic,
        completedTopics: now.completedTopics,
      );
    }
    next = next.copyWith(
      lastTopic: _opened ? () => now.lastTopic : null,
      completedTopics: {...next.completedTopics, ..._finished},
      storageError: now.storageError,
    );
    // A closed cubit keeps its state, so its changes must keep their origin.
    if (isClosed) return next;
    if (stored != null) _stored = stored;
    _settingsReset = false;
    _progressReset = false;
    _opened = false;
    _finished.clear();
    emit(next);
    return next;
  }

  void update(SettingsState settings) {
    final revision = ++_revision;
    emit(settings);
    if (repository == null || _restoring) return;
    // Serialize writes: a slow older write must never overwrite a newer setting.
    _pending = _pending.then((_) => withStoreLock(() => _write(revision)));
  }

  Future<void> _write(int revision) async {
    var failed = false;
    try {
      SettingsState merged;
      try {
        merged = _rebase(await repository!.load());
      } catch (_) {
        // The repository refuses to overwrite a value it could not read, and
        // everything still to be written waits for the next change.
        merged = state;
      }
      await repository!.save(merged);
      if (!isClosed) _stored = merged;
    } catch (_) {
      failed = true;
    }
    if (!isClosed && revision == _revision) {
      emit(state.copyWith(storageError: failed));
    }
  }

  Future<void> get flushed => _pending;

  /// Restores display and playback defaults. The learner's progress is not
  /// a display preference and survives; [resetProgress] clears it.
  void reset() {
    _settingsReset = true;
    update(
      SettingsState(
        lastTopic: state.lastTopic,
        completedTopics: state.completedTopics,
      ),
    );
  }

  void openTopic(String name) {
    _opened = true;
    update(state.copyWith(lastTopic: () => name));
  }

  void completeTopic(String name) {
    _finished.add(name);
    update(state.copyWith(completedTopics: {...state.completedTopics, name}));
  }

  void resetProgress() {
    _progressReset = true;
    _opened = false;
    _finished.clear();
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
    // No change here, so nothing that may bring in another tab's choice.
    if (locale == state.locale) return;
    update(state.copyWith(locale: () => locale));
  }

  void toggleDecimalView() =>
      update(state.copyWith(isDecimalView: !state.isDecimalView));
  void setDefaultSpeed(double speed) {
    if (!speed.isFinite || speed <= 0) return;
    final chosen = speed.clamp(.25, 4).toDouble();
    if (chosen == state.defaultPlaybackSpeed) return;
    update(state.copyWith(defaultPlaybackSpeed: chosen));
  }

  bool setShortcut(PlayerAction action, LogicalKeyboardKey key) {
    if (!SettingsState.isAssignableKey(key) ||
        state.shortcuts.entries.any(
          (e) => e.key != action && e.value == key.keyId,
        )) {
      return false;
    }
    if (state.shortcuts[action] == key.keyId) return true;
    update(state.copyWith(shortcuts: {...state.shortcuts, action: key.keyId}));
    return true;
  }
}
