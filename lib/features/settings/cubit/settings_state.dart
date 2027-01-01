import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

enum SolutionMode { guided, steps, result }

enum ExplanationLevel { short, detailed, hidden }

enum PlayerAction { play, previous, next, replay, result }

class SettingsState {
  static const languages = ['en', 'tr', 'zh', 'es', 'ru'];
  static final defaultShortcuts = Map<PlayerAction, int>.unmodifiable({
    PlayerAction.play: LogicalKeyboardKey.space.keyId,
    PlayerAction.previous: LogicalKeyboardKey.arrowLeft.keyId,
    PlayerAction.next: LogicalKeyboardKey.arrowRight.keyId,
    PlayerAction.replay: LogicalKeyboardKey.keyR.keyId,
    PlayerAction.result: LogicalKeyboardKey.keyS.keyId,
  });
  final ThemeMode themeMode;

  /// The dark theme is the green board instead of blue-black. Kept while the
  /// light theme is on, so the light/dark button returns to the board.
  final bool chalkboard;
  final Locale? locale;
  final bool isDecimalView;
  final double defaultPlaybackSpeed;
  final SolutionMode solutionMode;
  final ExplanationLevel explanationLevel;
  final bool reduceMotion;
  final bool predictions;
  final bool compact;
  final Map<PlayerAction, int> shortcutOverrides;
  final bool storageError;

  /// The catalog topic opened last, by [Enum.name], for "continue where you
  /// left off". Only topic names are kept, never matrices or answers.
  final String? lastTopic;

  /// Topics whose lesson the learner has played to the end.
  final Set<String> completedTopics;
  Map<PlayerAction, int> get shortcuts =>
      Map.unmodifiable({...defaultShortcuts, ...shortcutOverrides});

  const SettingsState({
    this.themeMode = ThemeMode.system,
    this.chalkboard = false,
    this.locale,
    this.isDecimalView = false,
    this.defaultPlaybackSpeed = 1,
    this.solutionMode = SolutionMode.guided,
    this.explanationLevel = ExplanationLevel.short,
    this.reduceMotion = false,
    this.predictions = true,
    this.compact = false,
    this.shortcutOverrides = const {},
    this.storageError = false,
    this.lastTopic,
    this.completedTopics = const {},
  });

  SettingsState copyWith({
    ThemeMode? themeMode,
    bool? chalkboard,
    Locale? Function()? locale,
    bool? isDecimalView,
    double? defaultPlaybackSpeed,
    SolutionMode? solutionMode,
    ExplanationLevel? explanationLevel,
    bool? reduceMotion,
    bool? predictions,
    bool? compact,
    Map<PlayerAction, int>? shortcuts,
    bool? storageError,
    String? Function()? lastTopic,
    Set<String>? completedTopics,
  }) => SettingsState(
    themeMode: themeMode ?? this.themeMode,
    chalkboard: chalkboard ?? this.chalkboard,
    locale: locale != null ? locale() : this.locale,
    isDecimalView: isDecimalView ?? this.isDecimalView,
    defaultPlaybackSpeed: defaultPlaybackSpeed ?? this.defaultPlaybackSpeed,
    solutionMode: solutionMode ?? this.solutionMode,
    explanationLevel: explanationLevel ?? this.explanationLevel,
    reduceMotion: reduceMotion ?? this.reduceMotion,
    predictions: predictions ?? this.predictions,
    compact: compact ?? this.compact,
    shortcutOverrides: shortcuts == null
        ? shortcutOverrides
        : Map.unmodifiable(shortcuts),
    storageError: storageError ?? this.storageError,
    lastTopic: lastTopic != null ? lastTopic() : this.lastTopic,
    completedTopics: completedTopics == null
        ? this.completedTopics
        : Set.unmodifiable(completedTopics),
  );

  /// [onto] with every setting that differs between [before] and this state
  /// taken from this state, and the topics finished or cleared since [before].
  SettingsState changesSince(
    SettingsState before, {
    required SettingsState onto,
  }) {
    T pick<T>(T Function(SettingsState) read) =>
        read(this) == read(before) ? read(onto) : read(this);
    final keys = {...onto.shortcuts};
    for (final action in PlayerAction.values) {
      final key = shortcuts[action]!;
      if (key == before.shortcuts[action] || key == keys[action]) continue;
      final freed = keys[action]!;
      keys[action] = key;
      // Chosen for another action meanwhile: that one goes back to the key it
      // had, or takes the one just given up.
      for (final other in PlayerAction.values) {
        if (other == action || keys[other] != key) continue;
        final earlier = before.shortcuts[other]!;
        keys[other] = keys.containsValue(earlier) ? freed : earlier;
      }
    }
    // One choice in Settings, so never half of each.
    final theme = pick((s) => (s.themeMode, s.chalkboard));
    return SettingsState(
      themeMode: theme.$1,
      chalkboard: theme.$2,
      locale: pick((s) => s.locale),
      isDecimalView: pick((s) => s.isDecimalView),
      defaultPlaybackSpeed: pick((s) => s.defaultPlaybackSpeed),
      solutionMode: pick((s) => s.solutionMode),
      explanationLevel: pick((s) => s.explanationLevel),
      reduceMotion: pick((s) => s.reduceMotion),
      predictions: pick((s) => s.predictions),
      compact: pick((s) => s.compact),
      shortcutOverrides: Map.unmodifiable(keys),
      storageError: onto.storageError,
      lastTopic: pick((s) => s.lastTopic),
      completedTopics: Set.unmodifiable({
        ...onto.completedTopics.difference(
          before.completedTopics.difference(completedTopics),
        ),
        ...completedTopics.difference(before.completedTopics),
      }),
    );
  }

  // Value equality lets the cubit skip emitting an unchanged state, which
  // rebuilt the whole MaterialApp (and both themes) after every save.
  @override
  bool operator ==(Object other) =>
      other is SettingsState &&
      other.themeMode == themeMode &&
      other.chalkboard == chalkboard &&
      other.locale == locale &&
      other.isDecimalView == isDecimalView &&
      other.defaultPlaybackSpeed == defaultPlaybackSpeed &&
      other.solutionMode == solutionMode &&
      other.explanationLevel == explanationLevel &&
      other.reduceMotion == reduceMotion &&
      other.predictions == predictions &&
      other.compact == compact &&
      mapEquals(other.shortcuts, shortcuts) &&
      other.storageError == storageError &&
      other.lastTopic == lastTopic &&
      setEquals(other.completedTopics, completedTopics);

  @override
  int get hashCode => Object.hash(
    themeMode,
    chalkboard,
    locale,
    isDecimalView,
    defaultPlaybackSpeed,
    solutionMode,
    explanationLevel,
    reduceMotion,
    predictions,
    compact,
    Object.hashAllUnordered(
      shortcuts.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    storageError,
    lastTopic,
    Object.hashAllUnordered(completedTopics),
  );

  Map<String, Object?> toJson() => {
    'version': 1,
    'theme': themeMode.name,
    'chalkboard': chalkboard,
    'locale': locale?.languageCode,
    'decimal': isDecimalView,
    'speed': defaultPlaybackSpeed,
    'mode': solutionMode.name,
    'explanation': explanationLevel.name,
    'reduceMotion': reduceMotion,
    'predictions': predictions,
    'compact': compact,
    'shortcuts': shortcuts.map((key, value) => MapEntry(key.name, value)),
    'lastTopic': lastTopic,
    'completed': (completedTopics.toList()..sort()),
  };

  factory SettingsState.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) throw const FormatException('Settings version');
    T choice<T extends Enum>(List<T> values, String key, T fallback) =>
        values.where((v) => v.name == json[key]).firstOrNull ?? fallback;
    final speed = json['speed'];
    final locale = json['locale'];
    final bindings = Map<PlayerAction, int>.of(defaultShortcuts);
    final saved = json['shortcuts'];
    if (saved is Map) {
      final candidate = <PlayerAction, int>{};
      for (final action in PlayerAction.values) {
        final id = saved[action.name];
        if (id is int && isAssignableKey(LogicalKeyboardKey(id))) {
          candidate[action] = id;
        }
      }
      if (candidate.length == PlayerAction.values.length &&
          candidate.values.toSet().length == candidate.length) {
        bindings.addAll(candidate);
      }
    }
    return SettingsState(
      themeMode: choice(ThemeMode.values, 'theme', ThemeMode.system),
      chalkboard: json['chalkboard'] == true,
      locale: locale is String && languages.contains(locale)
          ? Locale(locale)
          : null,
      isDecimalView: json['decimal'] == true,
      defaultPlaybackSpeed: speed is num && speed.isFinite && speed > 0
          ? speed.toDouble().clamp(.25, 4)
          : 1,
      solutionMode: choice(SolutionMode.values, 'mode', SolutionMode.guided),
      explanationLevel: choice(
        ExplanationLevel.values,
        'explanation',
        ExplanationLevel.short,
      ),
      reduceMotion: json['reduceMotion'] == true,
      predictions: json['predictions'] != false,
      compact: json['compact'] == true,
      shortcutOverrides: Map.unmodifiable(bindings),
      lastTopic: json['lastTopic'] is String
          ? json['lastTopic'] as String
          : null,
      completedTopics: Set.unmodifiable({
        if (json['completed'] case final List<Object?> names)
          for (final name in names)
            if (name is String) name,
      }),
    );
  }

  // Reserve navigation and text editing keys outside the player.
  static bool isAssignableKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.space ||
      key == LogicalKeyboardKey.arrowLeft ||
      key == LogicalKeyboardKey.arrowRight ||
      (key.keyId >= LogicalKeyboardKey.keyA.keyId &&
          key.keyId <= LogicalKeyboardKey.keyZ.keyId);
}
