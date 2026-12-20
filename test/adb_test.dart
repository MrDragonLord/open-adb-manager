import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_adb_manager/core/adb.dart';
import 'package:open_adb_manager/core/commands.dart';
import 'package:open_adb_manager/core/models.dart';

import 'support/runner.dart';

void main() {
  const target = Device('SERIAL', 'device');
  final fails = throwsA(isA<CommandError>());

  group('Connecting', () {
    test('requires an authorized target and a valid current Android user', () async {
      final runner = RecordingRunner((_) => output('unavailable'));
      final adb = Adb(runner);

      await expectLater(adb.attach(const Device('A', 'unauthorized')), fails);
      expect(runner.calls, isEmpty);

      await expectLater(adb.attach(target), fails);
      expect(runner.calls.single.args, ['-s', 'SERIAL', 'shell', 'am get-current-user']);
    });

    test('sends a six-digit pairing code only through stdin', () async {
      final runner = RecordingRunner((_) => output('Successfully paired'));
      final adb = Adb(runner);

      await expectLater(adb.wifi('phone:32100', code: 'abc'), throwsFormatException);
      await adb.wifi('phone:32100', code: '001234');

      expect(runner.calls.single.args, ['pair', 'phone:32100']);
      expect(runner.calls.single.input, '001234');
    });

    test('fails on connection errors even when the adb process exited normally', () async {
      final adb = Adb(RecordingRunner((_) => output('failed to connect to phone')));

      await expectLater(adb.wifi('phone:5555'), fails);
    });

    test('redacts a pairing code echoed by a failed subprocess', () async {
      final runner = RecordingRunner((_) => output('Pairing 123456 failed', code: 1));

      await expectLater(
        Adb(runner).wifi('phone:5555', code: '123456'),
        throwsA(
          isA<CommandError>().having(
            (error) => error.message,
            'message',
            isNot(contains('123456')),
          ),
        ),
      );
    });

    test('keeps pairing and connection advertisements separate', () {
      const listing = '''
List of discovered mdns services
sample _adb-tls-pairing._tcp. 192.168.1.20:32001
sample _adb-tls-connect._tcp. 192.168.1.20:33333
sample _adb-tls-connect._tcp. 192.168.1.20:33333
usb _adb._tcp [2001:db8::1]:5555
other _other._tcp. 192.168.1.20:8080
bad _adb._tcp. 10.1.1.1:80000
''';

      expect(wirelessServices(listing, pairing: true), ['192.168.1.20:32001']);
      expect(wirelessServices(listing, pairing: false), [
        '192.168.1.20:33333',
        '[2001:db8::1]:5555',
      ]);
      expect(splitEndpoint('2001:db8::1'), isNull);
    });

    test('validates addresses, including bracketed IPv6', () {
      expect(endpoint(' 10.1.1.9 ', ' 1234 '), '10.1.1.9:1234');
      expect(endpoint('phone.local', '5555'), 'phone.local:5555');
      expect(endpoint('2001:db8::1', '1234'), '[2001:db8::1]:1234');
      expect(endpoint('[::1]', '9000'), '[::1]:9000');

      for (final bad in ['', '1.2.3.400', 'a:123', '-p', 'one two', '/path']) {
        expect(() => endpoint(bad, '5555'), throwsFormatException);
      }

      for (final bad in ['', '0', '-1', '99999', 'a']) {
        expect(() => endpoint('phone', bad), throwsFormatException);
      }
    });
  });

  group('Scoped package commands', () {
    test('pins a serial and user, with keep-data requested explicitly', () async {
      final runner = RecordingRunner((args) {
        if (args.last == 'am get-current-user') {
          return output('12\n');
        }

        return output('Success');
      });

      final phone = await Adb(runner).attach(target);

      await phone.act(PackageAction.uninstall, 'org.sample', keepData: true);

      expect(runner.calls.last.args, [
        '-s',
        'SERIAL',
        'shell',
        "'pm' 'uninstall' '-k' '--user' '12' 'org.sample'",
      ]);

      await phone.install(['base.apk', 'split file.apk'], grant: true);

      expect(runner.calls.last.args, [
        '-s',
        'SERIAL',
        'install-multiple',
        '-r',
        '--user',
        '12',
        '-g',
        'base.apk',
        'split file.apk',
      ]);
    });

    test('refuses malformed package and permission names before spawning a process', () async {
      final runner = RecordingRunner((_) => output(''));
      final phone = Phone(Adb(runner), target, 0);

      await expectLater(phone.act(PackageAction.disable, 'app; extra'), throwsFormatException);
      await expectLater(phone.setPermission('app', '../other', true), throwsFormatException);
      await expectLater(phone.packagePaths('bad\napp'), throwsFormatException);
      await expectLater(phone.display(resolution: '1080x-1'), throwsFormatException);

      expect(runner.calls, isEmpty);
      expect(shellArg("user's file"), r"'user'\''s file'");
    });

    test('detects command failures on both output streams and misleading status text', () async {
      for (final (action, result) in [
        (PackageAction.clear, output('Failure [blocked]')),
        (PackageAction.enable, output('Package org.enabled new state: disabled-user')),
        (PackageAction.uninstall, output('Not a Success')),
        (PackageAction.restore, output('Package app.test not installed')),
        (PackageAction.stop, output('', error: 'Error: SecurityException')),
        (PackageAction.stop, output('daemon unreachable', code: 1)),
      ]) {
        final phone = Phone(Adb(RecordingRunner((_) => result)), target, 0);

        await expectLater(phone.act(action, 'app.test'), fails, reason: action.name);
      }
    });

    test('accepts success from install-existing for the active user', () async {
      final runner = RecordingRunner((_) => output('Package app.test installed for user: 12'));
      final phone = Phone(Adb(runner), target, 12);

      await phone.act(PackageAction.restore, 'app.test');

      expect(runner.calls.single.args.last, contains("'install-existing' '--user' '12'"));
    });

    test('falls back to legacy package listing without losing removed system apps', () async {
      final runner = RecordingRunner((args) {
        final command = args.last;

        if (command.contains('--show-versioncode')) {
          return output('Error: Unknown option --show-versioncode');
        }

        if (command.contains("'-f'")) {
          return output('package:/app/base.apk=app.live\npackage:/system/a.apk=app.removed');
        }

        if (command.contains("'-s'")) {
          return output('package:app.removed');
        }

        if (command.contains("'-d'")) {
          return output('');
        }

        return output('package:app.live');
      });
      final apps = await Phone(Adb(runner), target, 11).apps();

      expect(apps.first.installed, isTrue);
      expect(apps.last.installed, isFalse);
      expect(apps.last.system, isTrue);
      expect(runner.calls, hasLength(5));
      expect(runner.calls.map((call) => call.args.last), everyElement(endsWith("'--user' '11'")));
    });

    test('batches file sizes and leaves catalog totals intact', () async {
      final runner = RecordingRunner((_) => output('123 /data/with space/base.apk\nbad stat'));
      final phone = Phone(Adb(runner), target, 0);
      final sized = await phone.withBaseSizes([
        const AppEntry('app.one', path: '/data/with space/base.apk'),
        const AppEntry('app.two', path: '/a.apk', details: AppDetails(bytes: 789)),
        for (var i = 0; i < 48; i++) AppEntry('app.item$i', path: '/data/item$i.apk'),
      ]);

      expect(runner.calls, hasLength(2));
      expect(runner.calls.first.args.last, contains("'/data/with space/base.apk'"));
      expect(sized.first.bytes, 123);
      expect(sized[1].bytes, 789);
      expect(sized.last.bytes, 0);
    });

    test('removes the temporary reader when the device rejects it', () async {
      final runner = RecordingRunner((args) {
        if (args.last.contains('app_process')) {
          return output('Error: restricted');
        }

        return output('');
      });
      final phone = Phone(Adb(runner), target, 0);

      await expectLater(phone.readCatalog(Uint8List(4)), fails);

      final path = runner.calls.first.args.last;

      expect(path, startsWith('/data/local/tmp/open-adb-manager-'));
      expect(runner.calls.last.args.last, "'rm' '-f' '$path'");
    });

    test('uses binary screenshot output and rejects textual device errors', () async {
      final runner = RecordingRunner((_) => output('screen capture failed'));
      final phone = Phone(Adb(runner), target, 0);

      await expectLater(phone.screenshot(), fails);
      expect(runner.calls.single.args, ['-s', 'SERIAL', 'exec-out', 'screencap', '-p']);
    });
  });
}
