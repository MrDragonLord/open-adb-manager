import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'core/deck.dart';
import 'core/preferences.dart';
import 'l10n/generated/strings.dart';
import 'ui/kit.dart';
import 'ui/workspace.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LucideIcons.forceCompileTimeTreeShaking();

  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Inter'], license);

    final mono = await rootBundle.loadString('assets/fonts/JetBrainsMono-OFL.txt');
    yield LicenseEntryWithLineBreaks(['JetBrains Mono'], mono);
  });

  final store = PreferenceStore.local();
  final controller = Deck(await store.load(), store: store);

  runApp(OpenAdbManager(controller: controller));
  unawaited(controller.start());
}

class OpenAdbManager extends StatelessWidget {
  const OpenAdbManager({required this.controller, super.key});

  final Deck controller;

  static final _light = const Palette(false).theme();
  static final _dark = const Palette(true).theme();

  @override
  Widget build(BuildContext context) {
    return DeckScope(
      controller: controller,
      child: ListenableBuilder(
        listenable: controller,
        child: const WorkspaceView(),
        builder: (context, child) {
          final settings = controller.preferences;

          return MaterialApp(
            title: brand,
            debugShowCheckedModeBanner: false,
            locale: Locale(settings.language),
            supportedLocales: Strings.supportedLocales,
            localizationsDelegates: Strings.localizationsDelegates,
            theme: _light,
            darkTheme: _dark,
            themeMode: switch (settings.appearance) {
              Appearance.dark => ThemeMode.dark,
              Appearance.light => ThemeMode.light,
              Appearance.system => ThemeMode.system,
            },
            home: child,
          );
        },
      ),
    );
  }
}
