import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matriks/features/settings/cubit/settings_cubit.dart';
import 'package:matriks/features/settings/cubit/settings_state.dart';
import 'package:matriks/features/settings/data/preferences_repository.dart';
import 'package:matriks/features/practice/models/quiz_question.dart';
import 'package:matriks/features/step_player/cubit/player_cubit.dart';
import 'package:matrix_engine/matrix_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryPreferences implements PreferencesRepository {
  SettingsState? saved;
  bool fail = false;
  Completer<SettingsState?>? delayedRead;
  @override
  Future<SettingsState?> load() async {
    if (fail) throw StateError('unavailable');
    return delayedRead == null ? saved : delayedRead!.future;
  }

  @override
  Future<void> save(SettingsState settings) async {
    await Future<void>.delayed(Duration.zero);
    if (fail) throw StateError('unavailable');
    saved = SettingsState.fromJson(
      jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>,
    );
  }
}

/// Fails only to read, as a file another program holds open does.
class FlakyPreferences extends MemoryPreferences {
  int failedReads;
  FlakyPreferences(this.failedReads);
  @override
  Future<SettingsState?> load() {
    if (failedReads-- > 0) throw StateError('locked');
    return super.load();
  }
}

class FakeStore extends Fake implements SharedPreferencesAsync {
  final values = <String, String>{};
  @override
  Future<String?> getString(String key) async => values[key];
  @override
  Future<void> setString(String key, String value) async => values[key] = value;
}

class FlakyStore extends FakeStore {
  final Iterator<bool> _fails;
  FlakyStore(int failedReads)
    : _fails = List.filled(failedReads, true).iterator;
  @override
  Future<String?> getString(String key) {
    if (_fails.moveNext()) throw StateError('locked');
    return super.getString(key);
  }
}

class NoBackupStore extends FakeStore {
  @override
  Future<void> setString(String key, String value) {
    if (key.endsWith('unreadable')) throw StateError('full');
    return super.setString(key, value);
  }
}

void main() {
  test(
    'All preferences survive restart and reset without storing matrices',
    () async {
      final repository = MemoryPreferences();
      final cubit = SettingsCubit(repository: repository);
      cubit.update(
        cubit.state.copyWith(
          themeMode: ThemeMode.dark,
          locale: () => const Locale('zh'),
          isDecimalView: true,
          defaultPlaybackSpeed: 2.5,
          solutionMode: SolutionMode.result,
          explanationLevel: ExplanationLevel.hidden,
          reduceMotion: true,
          predictions: false,
          compact: true,
          lastTopic: () => 'eigen',
          completedTopics: {'rref', 'gauss'},
        ),
      );
      expect(
        cubit.setShortcut(PlayerAction.result, LogicalKeyboardKey.keyX),
        true,
      );
      await cubit.flushed;
      final restored = SettingsCubit(repository: repository);
      await restored.restore();
      expect(restored.state.toJson(), cubit.state.toJson());
      expect(repository.saved!.toJson().keys, isNot(contains('matrix')));
      expect(restored.state.completedTopics, {'rref', 'gauss'});
      restored.reset();
      await restored.flushed;
      // Resetting preferences keeps what the learner has done.
      expect(
        repository.saved!.toJson(),
        const SettingsState(
          lastTopic: 'eigen',
          completedTopics: {'gauss', 'rref'},
        ).toJson(),
      );
      restored.resetProgress();
      await restored.flushed;
      expect(repository.saved!.toJson(), const SettingsState().toJson());
      await cubit.close();
      await restored.close();
    },
  );
  test(
    'Rapid writes, failed storage and stale load preserve newest changes',
    () async {
      final repository = MemoryPreferences()
        ..delayedRead = Completer<SettingsState?>();
      final cubit = SettingsCubit(repository: repository);
      final loading = cubit.restore();
      cubit.setDefaultSpeed(2);
      cubit.setDefaultSpeed(3);
      repository.delayedRead!.complete(const SettingsState());
      await loading;
      await cubit.flushed;
      expect(cubit.state.defaultPlaybackSpeed, 3);
      expect(repository.saved!.defaultPlaybackSpeed, 3);
      repository.fail = true;
      cubit.setLocale(const Locale('es'));
      await cubit.flushed;
      expect(cubit.state.locale!.languageCode, 'es');
      expect(cubit.state.storageError, true);
      repository.fail = false;
      cubit.setDefaultSpeed(1);
      await cubit.flushed;
      expect(cubit.state.storageError, false);
      await cubit.close();
    },
  );
  test(
    'Untrusted preferences and shortcut collisions recover safely',
    () async {
      final s = SettingsState.fromJson({
        'version': 1,
        'speed': double.nan,
        'locale': 'xx',
        'theme': 'bad',
        'shortcuts': {'play': 32},
      });
      expect(s.defaultPlaybackSpeed, 1);
      expect(s.locale, isNull);
      expect(s.shortcuts, SettingsState.defaultShortcuts);
      expect(
        () => SettingsState.fromJson({'version': 2}),
        throwsFormatException,
      );
      final c = SettingsCubit();
      expect(
        c.setShortcut(PlayerAction.result, LogicalKeyboardKey.space),
        false,
      );
      expect(c.setShortcut(PlayerAction.result, LogicalKeyboardKey.tab), false);
      c.setDefaultSpeed(double.infinity);
      expect(c.state.defaultPlaybackSpeed, 1);
      c.setLocale(const Locale('xx'));
      expect(c.state.locale, isNull);
      await c.close();
    },
  );
  test(
    'Instant result rejects stale completion and static steps never animate',
    () async {
      final solution = GaussJordanSolver.solve(
        Matrix.fromInts([
          [1, 2],
          [2, 5],
        ]),
      );
      final player = PlayerCubit(solution);
      player.play();
      final revision = player.state.animationRevision;
      player.showResult();
      player.animationCompleted(revision);
      expect(player.state.mode, SolutionMode.result);
      expect(player.state.isAnimating, false);
      expect(player.state.currentStepIndex, 0);
      player.setMode(SolutionMode.steps);
      player.nextStep();
      player.play();
      expect(player.state.currentStepIndex, 1);
      expect(player.state.isAnimating, false);
      player.setMode(SolutionMode.guided);
      expect(player.state.isAnimating, true);
      player.animationCompleted(revision);
      expect(player.state.currentStepIndex, 1);
      await player.close();
    },
  );
  test(
    'All five ARBs have equal keys/placeholders and equivalent quiz identities',
    () {
      Map<String, dynamic> read(String code) =>
          jsonDecode(File('lib/l10n/app_$code.arb').readAsStringSync())
              as Map<String, dynamic>;
      final english = read('en');
      final keys = english.keys.where((k) => !k.startsWith('@')).toSet();
      final pattern = RegExp(r'\{([A-Za-z][A-Za-z0-9_]*)\}');
      final baseline = QuizBank.getQuestions(language: 'en');
      for (final code in SettingsState.languages) {
        final translated = read(code);
        expect(
          translated.keys.where((k) => !k.startsWith('@')).toSet(),
          keys,
          reason: code,
        );
        for (final key in keys) {
          expect((translated[key] as String).trim(), isNotEmpty);
          expect(
            pattern
                .allMatches(translated[key] as String)
                .map((m) => m[1])
                .toSet(),
            pattern.allMatches(english[key] as String).map((m) => m[1]).toSet(),
            reason: '$code:$key',
          );
        }
        final questions = QuizBank.getQuestions(language: code);
        for (var i = 0; i < questions.length; i++) {
          expect(questions[i].id, baseline[i].id);
          expect(questions[i].optionsLatex, baseline[i].optionsLatex);
          expect(questions[i].correctIndex, baseline[i].correctIndex);
          expect(questions[i].optionFeedback.length, 4);
        }
      }
    },
  );

  test('A slow store keeps the saved progress under early changes', () async {
    final repository = MemoryPreferences()
      ..delayedRead = Completer<SettingsState?>()
      ..saved = const SettingsState(
        themeMode: ThemeMode.dark,
        locale: Locale('tr'),
        lastTopic: 'rref',
        completedTopics: {'gauss', 'rref'},
      );
    final stored = repository.saved!;
    final cubit = SettingsCubit(repository: repository);
    addTearDown(cubit.close);
    final loading = cubit.restore();
    // The learner is faster than the store.
    cubit.openTopic('eigen');
    cubit.completeTopic('eigen');
    cubit.setDefaultSpeed(2);
    await cubit.flushed;
    expect(repository.saved, stored, reason: 'defaults were written');

    repository.delayedRead!.complete(stored);
    await loading;
    await cubit.flushed;
    const merged = SettingsState(
      themeMode: ThemeMode.dark,
      locale: Locale('tr'),
      defaultPlaybackSpeed: 2,
      lastTopic: 'eigen',
      completedTopics: {'gauss', 'rref', 'eigen'},
    );
    expect(cubit.state, merged);
    expect(repository.saved, merged);
  });

  test('Changes made before a failed load are still saved', () async {
    final repository = MemoryPreferences()
      ..delayedRead = Completer<SettingsState?>();
    final cubit = SettingsCubit(repository: repository);
    addTearDown(cubit.close);
    final loading = cubit.restore();
    cubit.setDefaultSpeed(2);
    repository.delayedRead!.completeError(StateError('unavailable'));
    await loading;
    await cubit.flushed;
    expect(repository.saved!.defaultPlaybackSpeed, 2);
    expect(cubit.state.storageError, isFalse);
  });

  const progress = SettingsState(
    themeMode: ThemeMode.dark,
    locale: Locale('tr'),
    lastTopic: 'rref',
    completedTopics: {'gauss', 'rref'},
  );

  test('Progress survives a failed read followed by a change', () async {
    final repository = FlakyPreferences(1)..saved = progress;
    final cubit = SettingsCubit(repository: repository);
    addTearDown(cubit.close);
    await cubit.restore();
    expect(cubit.state.storageError, isTrue);

    cubit.openTopic('eigen');
    await cubit.flushed;
    const merged = SettingsState(
      themeMode: ThemeMode.dark,
      locale: Locale('tr'),
      lastTopic: 'eigen',
      completedTopics: {'gauss', 'rref'},
    );
    expect(repository.saved, merged);
    expect(cubit.state, merged);
  });

  test('A reset made while the store answers is not undone by it', () async {
    for (final resetProgress in [false, true]) {
      final repository = MemoryPreferences()
        ..delayedRead = Completer<SettingsState?>()
        ..saved = progress;
      final cubit = SettingsCubit(repository: repository);
      addTearDown(cubit.close);
      final loading = cubit.restore();
      resetProgress ? cubit.resetProgress() : cubit.reset();
      repository.delayedRead!.complete(progress);
      await loading;
      await cubit.flushed;
      final expected = resetProgress
          ? const SettingsState(themeMode: ThemeMode.dark, locale: Locale('tr'))
          : const SettingsState(
              lastTopic: 'rref',
              completedTopics: {'gauss', 'rref'},
            );
      expect(cubit.state, expected, reason: 'progress reset: $resetProgress');
      expect(repository.saved, expected);
    }
  });

  test('Two open tabs keep the topics finished in each other', () async {
    final repository = MemoryPreferences()..saved = progress;
    final a = SettingsCubit(repository: repository);
    final b = SettingsCubit(repository: repository);
    addTearDown(a.close);
    addTearDown(b.close);
    await a.restore();
    await b.restore();

    a.completeTopic('eigen');
    await a.flushed;
    b.setThemeMode(ThemeMode.light);
    await b.flushed;
    expect(repository.saved!.completedTopics, {'gauss', 'rref', 'eigen'});
    expect(b.state.completedTopics, {'gauss', 'rref', 'eigen'});

    // A reset in one tab is not brought back by the other.
    a.resetProgress();
    await a.flushed;
    b.completeTopic('lu');
    await b.flushed;
    expect(repository.saved!.completedTopics, {'lu'});
  });

  test('Preferences this version cannot read are set aside', () async {
    for (final raw in ['{"version":2,"completed":["gauss"]}', 'not json']) {
      final store = FakeStore()..values['matriks.preferences.v1'] = raw;
      final repository = LocalPreferencesRepository(store);
      expect(await repository.load(), isNull);
      await repository.save(progress);
      expect(await repository.load(), progress);
      expect(store.values['matriks.preferences.unreadable'], raw);
    }
  });

  test('The chalkboard is a dark theme that survives a visit to light', () {
    final cubit = SettingsCubit();
    addTearDown(cubit.close);
    cubit.setThemeMode(ThemeMode.dark, chalkboard: true);
    cubit.toggleTheme(currentBrightness: Brightness.dark);
    expect(cubit.state.themeMode, ThemeMode.light);
    cubit.toggleTheme(currentBrightness: Brightness.light);
    expect(cubit.state.themeMode, ThemeMode.dark);
    expect(cubit.state.chalkboard, isTrue);
    final restored = SettingsState.fromJson(
      jsonDecode(jsonEncode(cubit.state.toJson())) as Map<String, dynamic>,
    );
    expect(restored, cubit.state);
    cubit.setThemeMode(ThemeMode.dark, chalkboard: false);
    expect(cubit.state.chalkboard, isFalse);
    // Preferences saved before the theme existed.
    expect(
      SettingsState.fromJson({'version': 1, 'theme': 'dark'}).chalkboard,
      isFalse,
    );
  });

  test('Quick changes after a failed read do not write over it', () async {
    final repository = FlakyPreferences(1)..saved = progress;
    final cubit = SettingsCubit(repository: repository);
    addTearDown(cubit.close);
    await cubit.restore();
    cubit
      ..openTopic('eigen')
      ..setDefaultSpeed(2);
    await cubit.flushed;
    const merged = SettingsState(
      themeMode: ThemeMode.dark,
      locale: Locale('tr'),
      defaultPlaybackSpeed: 2,
      lastTopic: 'eigen',
      completedTopics: {'gauss', 'rref'},
    );
    expect(repository.saved, merged);
    expect(cubit.state, merged);
  });

  test('Progress survives a read that keeps failing', () async {
    final store = FlakyStore(3);
    store.values['matriks.preferences.v1'] = jsonEncode(progress.toJson());
    final cubit = SettingsCubit(repository: LocalPreferencesRepository(store));
    addTearDown(cubit.close);
    await cubit.restore();
    cubit.openTopic('eigen');
    cubit.completeTopic('eigen');
    await cubit.flushed;
    SettingsState saved() => SettingsState.fromJson(
      jsonDecode(store.values['matriks.preferences.v1']!)
          as Map<String, dynamic>,
    );
    expect(saved(), progress, reason: 'an unread value was overwritten');
    expect(cubit.state.storageError, isTrue);

    // Once the store answers, what was held back is written with it.
    cubit.setDefaultSpeed(2);
    await cubit.flushed;
    expect(cubit.state.storageError, isFalse);
    expect(saved().completedTopics, {'gauss', 'rref', 'eigen'});
    expect(saved().locale, const Locale('tr'));
    expect(saved().lastTopic, 'eigen');
  });

  test('Changes queued when the app closes keep the saved progress', () async {
    final repository = MemoryPreferences()..saved = progress;
    final cubit = SettingsCubit(repository: repository);
    cubit
      ..openTopic('eigen')
      ..completeTopic('eigen');
    await cubit.close();
    await cubit.flushed;
    expect(repository.saved!.completedTopics, {'gauss', 'rref', 'eigen'});
    expect(repository.saved!.locale, const Locale('tr'));
  });

  test('Two open tabs keep each other\'s preferences and resets', () async {
    final repository = MemoryPreferences()..saved = progress;
    final a = SettingsCubit(repository: repository);
    final b = SettingsCubit(repository: repository);
    addTearDown(a.close);
    addTearDown(b.close);
    await a.restore();
    await b.restore();

    a.setLocale(const Locale('es'));
    a.completeTopic('lu');
    await a.flushed;
    b
      ..completeTopic('eigen')
      ..completeTopic('inverse');
    await b.flushed;
    expect(repository.saved!.locale, const Locale('es'));
    expect(repository.saved!.completedTopics, {
      'gauss',
      'rref',
      'lu',
      'eigen',
      'inverse',
    });

    // A has not seen B's topics, and clears them all the same.
    a.resetProgress();
    await a.flushed;
    expect(repository.saved!.completedTopics, isEmpty);
    b.setDefaultSpeed(2);
    await b.flushed;
    expect(repository.saved!.completedTopics, isEmpty);
    expect(repository.saved!.lastTopic, isNull);
  });

  test('A theme chosen while the store answers is taken whole', () async {
    final repository = MemoryPreferences()
      ..delayedRead = Completer<SettingsState?>();
    final cubit = SettingsCubit(repository: repository);
    addTearDown(cubit.close);
    final loading = cubit.restore();
    cubit.setThemeMode(ThemeMode.dark, chalkboard: false);
    repository.delayedRead!.complete(
      const SettingsState(themeMode: ThemeMode.light, chalkboard: true),
    );
    await loading;
    expect(cubit.state.themeMode, ThemeMode.dark);
    expect(cubit.state.chalkboard, isFalse);
  });

  test('A reset waits for a store that cannot be read', () async {
    for (final resetProgress in [false, true]) {
      final store = FlakyStore(2);
      store.values['matriks.preferences.v1'] = jsonEncode(progress.toJson());
      final cubit = SettingsCubit(
        repository: LocalPreferencesRepository(store),
      );
      addTearDown(cubit.close);
      await cubit.restore();
      resetProgress ? cubit.resetProgress() : cubit.reset();
      await cubit.flushed;
      expect(cubit.state.storageError, isTrue);
      cubit.setDefaultSpeed(2);
      await cubit.flushed;
      final saved = SettingsState.fromJson(
        jsonDecode(store.values['matriks.preferences.v1']!)
            as Map<String, dynamic>,
      );
      expect(saved.defaultPlaybackSpeed, 2);
      expect(saved.locale, resetProgress ? const Locale('tr') : null);
      expect(
        saved.completedTopics,
        resetProgress ? isEmpty : {'gauss', 'rref'},
      );
    }
  });

  test('An unreadable value stays until it has been set aside', () async {
    const raw = '{"version":2,"completed":["gauss"]}';
    final store = NoBackupStore()..values['matriks.preferences.v1'] = raw;
    final cubit = SettingsCubit(repository: LocalPreferencesRepository(store));
    addTearDown(cubit.close);
    await cubit.restore();
    cubit.setDefaultSpeed(2);
    await cubit.flushed;
    expect(store.values['matriks.preferences.v1'], raw);
    expect(cubit.state.storageError, isTrue);
  });

  test('Shortcuts chosen in two tabs are both kept', () async {
    final repository = MemoryPreferences()..saved = progress;
    final a = SettingsCubit(repository: repository);
    final b = SettingsCubit(repository: repository);
    addTearDown(a.close);
    addTearDown(b.close);
    await a.restore();
    await b.restore();
    a.setShortcut(PlayerAction.replay, LogicalKeyboardKey.keyQ);
    await a.flushed;
    b.setShortcut(PlayerAction.result, LogicalKeyboardKey.keyW);
    await b.flushed;
    final keys = repository.saved!.shortcuts;
    expect(keys[PlayerAction.replay], LogicalKeyboardKey.keyQ.keyId);
    expect(keys[PlayerAction.result], LogicalKeyboardKey.keyW.keyId);

    // The same key for two actions: the last choice stays usable.
    a.setShortcut(PlayerAction.play, LogicalKeyboardKey.keyP);
    await a.flushed;
    b.setShortcut(PlayerAction.next, LogicalKeyboardKey.keyP);
    await b.flushed;
    final last = repository.saved!.shortcuts;
    expect(last[PlayerAction.next], LogicalKeyboardKey.keyP.keyId);
    expect(last.values.toSet(), hasLength(last.length));
  });

  test('A lesson finished after a reset in another tab counts', () async {
    final repository = MemoryPreferences()..saved = progress;
    final a = SettingsCubit(repository: repository);
    final b = SettingsCubit(repository: repository);
    addTearDown(a.close);
    addTearDown(b.close);
    await a.restore();
    await b.restore();
    a.resetProgress();
    await a.flushed;
    b
      ..openTopic('rref')
      ..completeTopic('rref');
    await b.flushed;
    expect(repository.saved!.completedTopics, {'rref'});
    expect(repository.saved!.lastTopic, 'rref');
  });

  test('A shortcut conflict between tabs leaves other shortcuts alone', () {
    SettingsState keys(Map<PlayerAction, LogicalKeyboardKey> chosen) =>
        const SettingsState().copyWith(
          shortcuts: {
            ...SettingsState.defaultShortcuts,
            for (final e in chosen.entries) e.key: e.value.keyId,
          },
        );
    final merged = keys({PlayerAction.next: LogicalKeyboardKey.keyP})
        .changesSince(
          const SettingsState(),
          onto: keys({
            PlayerAction.replay: LogicalKeyboardKey.keyQ,
            PlayerAction.play: LogicalKeyboardKey.keyP,
          }),
        )
        .shortcuts;
    expect(merged, {
      ...SettingsState.defaultShortcuts,
      PlayerAction.next: LogicalKeyboardKey.keyP.keyId,
      PlayerAction.replay: LogicalKeyboardKey.keyQ.keyId,
    });
    // Play's earlier key is taken, so it gets the one Next gave up.
    final swapped = keys({PlayerAction.next: LogicalKeyboardKey.keyP})
        .changesSince(
          const SettingsState(),
          onto: keys({
            PlayerAction.play: LogicalKeyboardKey.keyP,
            PlayerAction.replay: LogicalKeyboardKey.space,
          }),
        )
        .shortcuts;
    expect(swapped[PlayerAction.play], LogicalKeyboardKey.arrowRight.keyId);
    expect(swapped.values.toSet(), hasLength(swapped.length));
  });

  test('Choosing the current value does not bring in another tab', () async {
    final repository = MemoryPreferences()..saved = progress;
    final cubit = SettingsCubit(repository: repository);
    addTearDown(cubit.close);
    await cubit.restore();
    repository.saved = progress.copyWith(
      locale: () => const Locale('es'),
      defaultPlaybackSpeed: 3,
      shortcuts: {
        ...progress.shortcuts,
        PlayerAction.replay: LogicalKeyboardKey.keyQ.keyId,
      },
    );
    cubit
      ..setLocale(const Locale('tr'))
      ..setDefaultSpeed(1);
    expect(
      cubit.setShortcut(PlayerAction.replay, LogicalKeyboardKey.keyR),
      isTrue,
    );
    await cubit.flushed;
    expect(cubit.state, progress);
  });
}
