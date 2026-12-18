import 'package:material_ui/material_ui.dart';

import 'brand/theme.dart';
import 'l10n/app_localizations.dart';
import 'state/app_state.dart';
import 'ui/shell.dart';

/// Gives the pages the app's state, and rebuilds them when it changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

class FamulusApp extends StatelessWidget {
  const FamulusApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => MaterialApp(
          title: 'Famulus',
          debugShowCheckedModeBanner: false,
          theme: famulusTheme(Brightness.light),
          darkTheme: famulusTheme(Brightness.dark),
          themeMode: state.settings.themeMode,
          locale: state.settings.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
          home: const Shell(),
        ),
      ),
    );
  }
}
