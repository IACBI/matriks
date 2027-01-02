import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'l10n/generated/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/chalk.dart';
import 'features/settings/cubit/settings_cubit.dart';
import 'features/settings/cubit/settings_state.dart';
import 'core/widgets/focus_ring.dart';
import 'core/widgets/studio_shell.dart';
import 'features/settings/data/preferences_repository.dart';

class MatrixEducatorApp extends StatelessWidget {
  final PreferencesRepository? preferences;

  /// Preferences already read from [preferences]. When absent they are
  /// restored asynchronously after the first frame.
  final SettingsState? initialSettings;
  const MatrixEducatorApp({super.key, this.preferences, this.initialSettings});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final initial = initialSettings;
        if (initial != null) {
          return SettingsCubit(repository: preferences, initial: initial);
        }
        return SettingsCubit(repository: preferences)..restore();
      },
      child: BlocBuilder<SettingsCubit, SettingsState>(
        builder: (context, settings) {
          // The system's own setting already shortens page transitions; the
          // app's has to ask for it.
          ThemeData still(ThemeData theme) => settings.reduceMotion
              ? theme.copyWith(
                  pageTransitionsTheme:
                      theme.extension<BoardStyle>()?.chalk ?? false
                      ? onChalkboard(_noTransitions)
                      : _noTransitions,
                )
              : theme;
          return MaterialApp(
            // Resolved per locale so the task switcher matches the interface.
            onGenerateTitle: (context) =>
                AppLocalizations.of(context)?.appTitle ??
                'Matriks · Linear Algebra',
            debugShowCheckedModeBanner: false,
            theme: still(AppTheme.studio(false, compact: settings.compact)),
            darkTheme: still(
              AppTheme.studio(
                true,
                compact: settings.compact,
                chalkboard: settings.chalkboard,
              ),
            ),
            themeMode: settings.themeMode,
            locale: settings.locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            localeListResolutionCallback: (preferred, supported) {
              for (final locale in preferred ?? <Locale>[]) {
                if (SettingsState.languages.contains(locale.languageCode)) {
                  return Locale(locale.languageCode);
                }
              }
              return const Locale('en');
            },
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations:
                    settings.reduceMotion ||
                    MediaQuery.disableAnimationsOf(context),
              ),
              // While the theme fades to or from the chalkboard the pages are
              // partly see-through, and no board stands behind them yet.
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceDim,
                child: FocusRing(child: child!),
              ),
            ),
            home: const StudioShell(),
          );
        },
      ),
    );
  }
}

final _noTransitions = PageTransitionsTheme(
  builders: {
    for (final platform in TargetPlatform.values)
      platform: const _NoTransition(),
  },
);

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
