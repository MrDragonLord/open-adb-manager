import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_adb_manager/core/adb.dart';
import 'package:open_adb_manager/core/commands.dart';
import 'package:open_adb_manager/core/deck.dart';
import 'package:open_adb_manager/core/models.dart';
import 'package:open_adb_manager/core/preferences.dart';
import 'package:path/path.dart' as p;

import '../tool/sample_device.dart';
import 'support/runner.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Device session', () {
    late Deck deck;
    late RecordingRunner runner;

    var user = 0;
    var devices = '';
    var catalog = '';
    final png = File('linux/open-adb-manager.png').readAsBytesSync();
    final encoded = base64Encode(png);

    setUp(() {
      user = 0;
      catalog = '';
      devices = 'A device model:One transport_id:1\nB device model:Two transport_id:2';
      runner = RecordingRunner((args) {
        final command = args.last;

        if (args.first == 'devices') {
          return output(devices);
        }

        if (command == 'am get-current-user') {
          return output('$user');
        }

        if (command.startsWith('getprop')) {
          return output('[ro.build.version.release]: [14]');
        }

        if (command.startsWith('stat')) {
          return output('${100 + user} /system/test.apk');
        }

        if (command.contains('app_process')) {
          return output(catalog);
        }

        if (command.contains("'-f'")) {
          return output('package:/system/test.apk=org.test versionCode:9');
        }

        if (command.contains("'-d'")) {
          return output('');
        }

        return output('package:org.test');
      });

      deck = Deck(Preferences(language: 'en', catalog: false), client: Adb(runner));
      addTearDown(deck.dispose);
    });

    test('first connection loads icons once and repeats after a device switch', () async {
      final session = Deck(Preferences(), client: Adb(runner));
      addTearDown(session.dispose);
      catalog = '{"id":"org.test","label":"Test APK","icon":"$encoded","bytes":532}';
      final states = <bool>[];
      session.addListener(() => states.add(session.loadingIcons));

      await session.refresh();

      expect(session.catalogError, isNull);
      expect(session.apps.single.name, 'Test APK');
      expect(session.apps.single.icon, png);
      expect(session.apps.single.bytes, 532);
      expect(states, contains(true));
      expect(session.loadingIcons, isFalse);

      final launches = runner.calls.where((call) => call.args.last.contains('app_process'));
      await session.refresh();

      expect(launches, hasLength(1));
      expect(session.hasIcons, isTrue);

      await session.refresh(serial: 'B');

      expect(launches, hasLength(2));
      expect(launches.last.args.take(2), ['-s', 'B']);
    });

    test('a catalog without icons keeps the real labels and reports the missing images', () async {
      deck.preferences.catalog = true;
      catalog = '{"id":"org.test","label":"Test APK"}';

      await deck.refresh();

      expect(deck.iconsMissing, isTrue);
      expect(deck.apps.single.name, 'Test APK');
      expect(deck.apps.single.bytes, 100);

      catalog = '{"id":"org.test","label":"Test APK","icon":"$encoded"}';
      await deck.loadCatalog();

      expect(deck.iconsMissing, isFalse);
      expect(deck.hasIcons, isTrue);
      expect(deck.apps.single.bytes, 100);

      catalog = '{"id":"org.test","label":"Updated","icon":"!"}';
      await deck.loadCatalog();

      expect(deck.iconsMissing, isTrue);
      expect(deck.apps.single.name, 'Updated');
      expect(deck.apps.single.icon, png);
      expect(deck.apps.single.bytes, 100);
    });

    test('disabling automatic icon loading keeps the device untouched', () async {
      await deck.refresh();

      expect(runner.calls.any((call) => call.args.contains('push')), isFalse);
      expect(deck.apps.single.bytes, 100);
    });

    test('keeps selection on refresh but clears it on a device or profile switch', () async {
      await deck.refresh();

      expect(deck.device?.serial, 'A');
      expect(deck.apps.single.bytes, 100);

      deck.selection.ids.add('org.test');
      await deck.refresh();

      expect(deck.selection.ids, {'org.test'});

      user = 11;
      await deck.refresh();

      expect(deck.info.user, 11);
      expect(deck.apps.single.bytes, 111);
      expect(deck.selection.ids, isEmpty);

      deck.selection.ids.add('org.test');
      await deck.refresh(serial: 'B');

      expect(deck.device?.serial, 'B');
      expect(deck.selection.ids, isEmpty);
      expect(runner.calls.last.args.take(2), ['-s', 'B']);
    });

    test('removes stale app data after loss of authorization', () async {
      await deck.refresh();

      deck.selection.ids.add('org.test');
      devices = 'A unauthorized transport_id:1';
      await deck.refresh();

      expect(deck.available, isFalse);
      expect(deck.apps, isEmpty);
      expect(deck.selection.ids, isEmpty);
      expect(deck.info.release, isEmpty);
      expect(deck.device?.state, 'unauthorized');
    });

    test('refresh reflects package state changes on a simulated phone', () async {
      final deck = Deck(Preferences(catalog: false), client: SampleAdb());
      addTearDown(deck.dispose);
      await deck.refresh();

      final app = deck.visible.firstWhere((entry) => !entry.disabled);

      deck.selection.ids.add(app.id);
      await deck.apply(PackageAction.disable, deck.selected);

      expect(deck.selection.ids, isEmpty);
      expect(deck.apps.singleWhere((entry) => entry.id == app.id).disabled, isTrue);

      await deck.apply(PackageAction.uninstall, [app]);

      final removed = deck.apps.singleWhere((entry) => entry.id == app.id);

      expect(removed.installed, isFalse);

      await deck.apply(PackageAction.restore, [removed]);
      await deck.refresh();

      expect(deck.apps.singleWhere((entry) => entry.id == app.id).installed, isTrue);
    });

    test('cancels the queue only after the current operation finishes', () async {
      final first = Completer<String>();
      final calls = <String>[];
      final result = deck.batch(['first', 'second'], (item) {
        calls.add(item);

        return first.future;
      });

      expect(deck.busy, isTrue);
      expect(deck.operationItem, 'first');
      expect(await deck.perform(() async => 'blocked'), isNull);

      deck.cancelAfterItem();
      expect(deck.cancelling, isTrue);

      first.complete('done');

      final report = await result;

      expect(report!.cancelled, isTrue);
      expect(report.successes, {'first': 'done'});
      expect(calls, ['first']);
      expect(deck.operationTotal, 0);
      expect(deck.busy, isFalse);
    });

    test('records an individual failure and continues with subsequent packages', () async {
      final report = await deck.batch(['bad', 'good'], (item) async {
        if (item == 'bad') {
          throw const CommandError('blocked by Android');
        }

        return 'ok';
      });

      expect(report!.completed, 2);
      expect(report.cancelled, isFalse);
      expect(report.errors, {'bad': 'blocked by Android'});
      expect(report.successes, {'good': 'ok'});
    });

    test('only persists opt-in connection addresses, never pairing endpoints', () async {
      await deck.wireless('test:5555');
      expect(deck.preferences.addresses, isEmpty);

      deck.preferences.rememberAddresses = true;
      await deck.wireless('test:33000', code: '000123');
      await deck.wireless('test:34000');
      await deck.wireless('test:34000');

      expect(deck.preferences.addresses, ['test:34000']);
      expect(jsonEncode(deck.preferences.toJson()), isNot(contains('000123')));
    });
  });

  group('Settings', () {
    test('icons load by default and an explicit opt-out survives a restart', () {
      expect(Preferences().catalog, isTrue);
      expect(Preferences.fromJson({}).catalog, isTrue);
      expect(Preferences.fromJson(Preferences(catalog: false).toJson()).catalog, isFalse);
    });

    test('ignores malformed fields and address history when storage is disabled', () {
      final prefs = Preferences.fromJson({
        'language': 'unknown',
        'appearance': 54,
        'addresses': ['private:5555'],
        'favorites': ['wm size', 7, null],
        'catalog': 'true',
      });

      expect(languages, contains(prefs.language));
      expect(prefs.appearance, Appearance.dark);
      expect(prefs.addresses, isEmpty);
      expect(prefs.favorites, ['wm size']);
      expect(prefs.catalog, isFalse);
      expect(prefs.toJson(), isNot(contains('addresses')));
    });

    test('leaves malformed files alone and serializes overlapping preferences writes', () async {
      final temp = await Directory.systemTemp.createTemp('open-adb-settings-');
      addTearDown(() => temp.delete(recursive: true));

      final file = File(p.join(temp.path, 'settings.json'));
      final store = PreferenceStore(file);

      await file.writeAsString('not JSON');

      final settings = await store.load();

      expect(settings.rememberAddresses, isFalse);
      expect(await file.readAsString(), 'not JSON');

      settings.language = 'de';
      final first = store.save(settings);

      settings.language = 'es';
      settings.appearance = Appearance.light;
      await Future.wait([first, store.save(settings)]);

      final saved = await store.load();

      expect(saved.language, 'es');
      expect(saved.appearance, Appearance.light);
      expect(temp.listSync(), hasLength(1));
    });
  });
}
