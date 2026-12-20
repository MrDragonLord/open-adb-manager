import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_adb_manager/core/adb.dart';
import 'package:open_adb_manager/core/deck.dart';
import 'package:open_adb_manager/core/models.dart';
import 'package:open_adb_manager/core/preferences.dart';
import 'package:open_adb_manager/main.dart';
import 'package:open_adb_manager/ui/artwork.dart';
import 'package:open_adb_manager/ui/kit.dart';

import '../tool/fonts.dart';
import '../tool/sample_device.dart';
import 'support/runner.dart';

Future<Deck> _mount(
  WidgetTester tester, {
  bool withSampleDevice = true,
  String language = 'en',
  Size size = const Size(1320, 820),
  RecordingRunner? runner,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;

  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);

  final deck = Deck(
    Preferences(language: language, catalog: false),
    client: withSampleDevice ? SampleAdb() : Adb(runner ?? RecordingRunner((_) => output(''))),
  );
  addTearDown(deck.dispose);

  if (withSampleDevice) {
    await deck.refresh();
  }

  await tester.pumpWidget(OpenAdbManager(controller: deck));
  await tester.pumpAndSettle();

  return deck;
}

Finder _byId(String id) => find.byKey(ValueKey(id));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _shortcut(WidgetTester tester, LogicalKeyboardKey key) async {
  final modifier = Platform.isMacOS ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft;

  await tester.sendKeyDownEvent(modifier);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(modifier);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  testWidgets('a package with a real icon uses the PNG instead of a placeholder', (tester) async {
    final png = File('linux/open-adb-manager.png').readAsBytesSync();
    final entry = AppEntry('org.example', details: AppDetails(icon: png));

    await tester.pumpWidget(
      Directionality(textDirection: TextDirection.ltr, child: PackageIcon(entry)),
    );

    expect(tester.widget<Image>(find.byType(Image)).image, isA<MemoryImage>());
    expect(find.byType(Icon), findsNothing);
  });

  for (final language in languages.keys) {
    testWidgets('empty APK queue does not run commands in $language', (tester) async {
      final runner = RecordingRunner((_) => output(''));
      final deck = await _mount(
        tester,
        withSampleDevice: false,
        size: const Size(860, 560),
        language: language,
        runner: runner,
      );
      const target = Device('emulator-5554', 'device', model: 'Test device');

      deck.device = target;
      deck.devices = [target];
      deck.phone = Phone(Adb(runner), target, 0);
      deck.change();
      await tester.pumpAndSettle();

      final s = tester.element(_byId('app-search')).s;
      await _tap(tester, find.widgetWithText(DeckButton, s.install));

      expect(find.text(s.loadInstallList), findsOneWidget);
      expect(find.text(s.installListHelp), findsOneWidget);
      final save = find.widgetWithText(DeckButton, s.saveInstallList);
      final install = find.widgetWithText(DeckButton, '${s.install} (0)');

      expect(tester.widget<DeckButton>(save).onPressed, isNull);
      expect(tester.widget<DeckButton>(install).onPressed, isNull);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text(s.cancel));

      expect(runner.calls, isEmpty);
    });

    testWidgets('all tabs fit the minimum desktop window in $language', (tester) async {
      final deck = await _mount(tester, size: const Size(860, 560), language: language);
      final context = tester.element(_byId('app-search'));
      final wizard = find.widgetWithText(DeckButton, context.s.debloat);
      final selection = find.text(context.s.selected);

      expect(tester.getBottomLeft(wizard).dy, lessThan(tester.getTopLeft(selection).dy - 11));

      for (final section in Workspace.values) {
        await _tap(tester, find.byKey(ValueKey(section)));

        expect(deck.workspace, section);
        expect(tester.takeException(), isNull);
      }

      deck.preferences.appearance = Appearance.light;
      deck.preferences.compact = true;
      deck.navigate(Workspace.apps);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Aegis'), findsOneWidget);
    });
  }

  testWidgets('changes languages in place and preserves the active selection', (tester) async {
    final deck = await _mount(tester);
    final first = deck.visible.first;

    await _tap(tester, find.descendant(of: _byId(first.id), matching: find.byType(Checkbox)));
    await _tap(tester, _byId('language'));
    await _tap(tester, find.text('Русский'));

    expect(deck.preferences.language, 'ru');
    expect(find.text('Приложения'), findsOneWidget);
    expect(deck.selection.ids, {first.id});
  });

  testWidgets('search, select all and Escape act only on the applications tab', (tester) async {
    final deck = await _mount(tester);

    await _shortcut(tester, LogicalKeyboardKey.keyF);

    final search = _byId('app-search');

    expect(tester.widget<TextField>(search).focusNode!.hasFocus, isTrue);

    await tester.enterText(search, 'org.mozilla.firefox');
    await tester.pumpAndSettle();

    expect(deck.visible.single.name, 'Firefox');

    await _tap(tester, _byId('select-all'));

    expect(deck.selection.ids, {'org.mozilla.firefox'});

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(deck.selection.query.search, isEmpty);
    expect(deck.selection.ids, hasLength(1));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(deck.selection.ids, isEmpty);

    await _shortcut(tester, LogicalKeyboardKey.keyA);
    expect(deck.selection.ids.length, deck.visible.length);

    await _tap(tester, find.byKey(const ValueKey(Workspace.console)));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(deck.selection.ids.length, deck.visible.length);
  });

  testWidgets('Shift selects the visible range and filtering keeps it', (tester) async {
    final deck = await _mount(tester);
    final apps = deck.visible.take(4).toList();

    Finder checkbox(AppEntry app) =>
        find.descendant(of: _byId(app.id), matching: find.byType(Checkbox));

    await _tap(tester, checkbox(apps.first));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await _tap(tester, checkbox(apps.last));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

    expect(deck.selection.ids, apps.map((item) => item.id).toSet());

    await _tap(tester, find.byKey(const ValueKey(PackageFilter.user)));

    expect(deck.selection.ids, hasLength(4));
    expect(deck.visible.every((entry) => !entry.system), isTrue);
  });

  testWidgets('disable requires confirmation and can be undone through the disabled tab', (
    tester,
  ) async {
    final deck = await _mount(tester);
    final first = deck.visible.first;

    Future<void> start(String action) async {
      await _tap(tester, _byId('batch-actions'));
      await _tap(tester, find.text(action));
      await _tap(tester, _byId('apply-batch'));

      expect(find.byType(Sheet), findsOneWidget);
    }

    Future<void> confirm(String action) => _tap(
      tester,
      find.descendant(of: find.byType(Sheet), matching: find.text(action)),
    );

    await _tap(tester, find.descendant(of: _byId(first.id), matching: find.byType(Checkbox)));
    await start('Disable');
    await confirm('Cancel');

    expect(deck.visible.first.disabled, isFalse);
    expect(deck.selection.ids, contains(first.id));

    await start('Disable');
    await confirm('Disable');
    await _tap(tester, find.byKey(const ValueKey(PackageFilter.disabled)));

    expect(deck.visible.first.id, first.id);
    expect(deck.visible.first.disabled, isTrue);

    await _tap(tester, find.descendant(of: _byId(first.id), matching: find.byType(Checkbox)));
    await start('Enable');
    await confirm('Enable');

    expect(deck.visible.any((entry) => entry.id == first.id), isFalse);
    expect(deck.selection.ids, isEmpty);
  });

  testWidgets('wireless pairing and connecting use separate ports', (tester) async {
    final runner = RecordingRunner((args) => output(args.first == 'devices' ? '' : 'OK'));
    final deck = await _mount(tester, withSampleDevice: false, runner: runner);

    await _tap(tester, find.text('Connect via Wi-Fi').first);
    await _tap(tester, find.text('Pair'));
    await tester.enterText(_byId('wifi-host'), '192.168.1.20');
    await tester.enterText(_byId('wifi-port'), '33123');
    await tester.enterText(_byId('wifi-code'), '006677');
    await _tap(tester, _byId('wifi-submit'));

    expect(runner.calls.single.args, ['pair', '192.168.1.20:33123']);
    expect(runner.calls.single.input, '006677');
    expect(_byId('wifi-code'), findsNothing);
    expect(tester.widget<TextField>(_byId('wifi-port')).controller!.text, isEmpty);

    await tester.enterText(_byId('wifi-port'), '44000');
    await _tap(tester, _byId('wifi-submit'));

    expect(runner.calls[1].args, ['connect', '192.168.1.20:44000']);
    expect(deck.preferences.addresses, isEmpty);
    expect(find.byType(Sheet), findsNothing);
  });

  testWidgets('selecting a discovered address fills the form without connecting', (tester) async {
    final runner = RecordingRunner((_) => output('phone _adb-tls-connect._tcp. 10.1.1.3:37263'));

    await _mount(tester, withSampleDevice: false, runner: runner);
    await _tap(tester, find.text('Connect via Wi-Fi').first);
    await _tap(tester, _byId('wifi-discover'));
    await _tap(tester, find.text('10.1.1.3:37263'));

    expect(tester.widget<TextField>(_byId('wifi-host')).controller!.text, '10.1.1.3');
    expect(tester.widget<TextField>(_byId('wifi-port')).controller!.text, '37263');
    expect(runner.calls.single.args, ['mdns', 'services']);

    await tester.enterText(_byId('wifi-host'), '10.1.1.5:45555');
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(_byId('wifi-port')).controller!.text, '45555');
    expect(runner.calls, hasLength(1));
  });
}
