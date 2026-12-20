import 'package:flutter_test/flutter_test.dart';
import 'package:open_adb_manager/core/models.dart';
import 'package:open_adb_manager/core/selection.dart';

void main() {
  group('Device discovery', () {
    test('skips daemon output and distinguishes USB, wireless and permission states', () {
      final devices = Device.parse('''
* daemon not running; starting now at tcp:5037
* daemon started successfully
List of devices attached
USB123 device usb:1-1 model:Example_Phone_5 transport_id:5
10.0.0.17:43990 offline transport_id:6
ABC unauthorized
BCD no permissions (missing udev rules)
serial._adb-tls-connect._tcp device model:Pixel
''');

      expect(devices, hasLength(5));
      expect(
        devices.first,
        const Device('USB123', 'device', model: 'Example Phone 5', transport: '5'),
      );
      expect(devices.first.wifi, isFalse);
      expect(devices[1].wifi, isTrue);
      expect(devices[1].ready, isFalse);
      expect(devices[2].state, 'unauthorized');
      expect(devices[3].state, 'no permissions');
      expect(devices.last.wifi, isTrue);
    });

    test('reads active display overrides, battery scale and filesystem usage', () {
      final info = DeviceInfo.parse('''
[ro.product.manufacturer]: [Vendor]
[ro.product.model]: [Model 9]
[ro.build.version.release]: [14]
[ro.build.version.sdk]: [34]
MemTotal:         4096 kB
MemAvailable:     1024 kB
  AC powered: false
  USB powered: true
  level: 123
  scale: 200
Physical size: 1080x2340
Override size: 720x1560
Physical density: 440
Override density: 320
Filesystem        1K-blocks   Used Available Use% Mounted on
/dev/block/dm-3       50000   3250     46750   7% /data
''', 12);

      expect(info.user, 12);
      expect(info.brand, 'Vendor');
      expect(info.model, 'Model 9');
      expect(info.sdk, '34');
      expect(info.resolution, '720x1560');
      expect(info.density, '320');
      expect(info.memoryUsed, 3072 * 1024);
      expect(info.diskTotal, 50000 * 1024);
      expect(info.diskUsed, 3250 * 1024);
      expect(info.battery, 62);
      expect(info.charging, isTrue);
      expect(DeviceInfo.parse('level: 100\nscale: 0', 0).battery, isNull);
    });

    test('sorts processes by resident bytes', () {
      final entries = ProcessEntry.parse('''
  PID USER       RSS NAME
   10 root       512 init
  123 u0_a18   12000 app.example:worker
''');

      expect(entries.first.name, 'app.example:worker');
      expect(entries.first.memory, 12000 * 1024);
      expect(entries.last.pid, '10');
    });
  });

  group('Package data', () {
    test('distinguishes removed packages from disabled apps and parses equals in paths', () {
      final apps = AppEntry.parse(
        packages: '''
package:/data/app/~~secret==/app.test-A3==/base.apk=app.test versionCode:907
package:/system/app/Example/ExampleReader.apk=org.example.reader versionCode:123
package:/system/app/Old/Old.apk=org.example.old
package:android
package:invalid/name
package:bad..name
package:app.test versionCode:not-a-number
''',
        installed: 'package:android\r\npackage:app.test\r\npackage:org.example.reader\r\n',
        system: 'package:android\npackage:org.example.reader\npackage:org.example.old',
        disabled: 'package:org.example.reader\npackage:org.example.old',
      );

      expect(apps, hasLength(4));
      expect(apps.first.path, '/data/app/~~secret==/app.test-A3==/base.apk');
      expect(apps.first.versionCode, '907');
      expect(apps.first.matches(PackageFilter.user), isTrue);
      expect(apps[1].name, 'Example Reader');
      expect(apps[1].matches(PackageFilter.disabled), isTrue);
      expect(apps[1].matches(PackageFilter.system), isTrue);
      expect(apps[2].matches(PackageFilter.removed), isTrue);
      expect(apps[2].matches(PackageFilter.disabled), isFalse);
      expect(apps[2].matches(PackageFilter.all), isFalse);
      expect(apps.last.name, 'Android');
    });

    test('ignores malformed catalog rows and strips control characters from labels', () {
      final details = AppDetails.parse(r'''
WARNING: message
{"id":"app.one","label":"A\u202eB\nC","bytes":12345,"version":"9.2","icon":"AQID"}
{"id":"app.bad","label":"Original name","icon":"!"}
{"id":"../invalid"}
{"id":"app.truncated"
{"id":"app.two","label":"Лента"}
''');

      expect(details.keys, ['app.one', 'app.bad', 'app.two']);
      expect(details['app.one']!.name, 'A B C');
      expect(details['app.one']!.icon, isNull);
      expect(details['app.bad']!.name, 'Original name');
      expect(details['app.bad']!.icon, isNull);
      expect(details['app.one']!.bytes, 12345);
      expect(details['app.two']!.name, 'Лента');
    });

    test('isolates runtime permissions to one Android user', () {
      const dump = '''
  install permissions:
    android.permission.INTERNET: granted=true
  User 0: installed=true
    runtime permissions:
      android.permission.CAMERA: granted=true, flags=[ USER_SET ]
  User 10: installed=true
    runtime permissions:
      android.permission.CAMERA: granted=false, flags=[]
      android.permission.RECORD_AUDIO: granted=true
    enabledComponents:
      org.example.Other: granted=true
''';

      final entries = PermissionInfo.parse(dump, 10);

      expect(entries.map((item) => item.name), [
        'android.permission.CAMERA',
        'android.permission.RECORD_AUDIO',
      ]);
      expect(entries.first.granted, isFalse);
      expect(PermissionInfo.parse(dump, 0).single.granted, isTrue);
      expect(PermissionInfo.parse(dump, 1), isEmpty);
    });

    test('applies only valid actions for the current package state', () {
      const removed = AppEntry('app.removed', system: true, installed: false);
      const disabled = AppEntry('app.disabled', disabled: true);

      expect(PackageAction.restore.appliesTo(removed), isTrue);
      expect(PackageAction.disable.appliesTo(removed), isFalse);
      expect(PackageAction.disable.appliesTo(disabled), isFalse);
      expect(PackageAction.enable.appliesTo(disabled), isTrue);
      expect(PackageAction.launch.appliesTo(disabled), isFalse);
      expect(PackageAction.clear.destructive, isTrue);
      expect(PackageAction.uninstall.destructive, isTrue);
    });
  });

  group('Selection, sorting and presets', () {
    const apps = [
      AppEntry(
        'app.a',
        details: AppDetails(name: 'Reader', bytes: 640),
        versionCode: '9',
      ),
      AppEntry(
        'app.b',
        details: AppDetails(name: 'Reader', bytes: 850),
        versionCode: '10',
      ),
      AppEntry('app.c', system: true, disabled: true),
      AppEntry('app.d', installed: false),
    ];

    test('uses all search terms, sorts versions numerically and sizes largest first', () {
      final query = AppQuery(search: ' READER  app.b ');

      expect(query.apply(apps, {}).single.id, 'app.b');

      query.search = '';
      query.orderBy(SortField.version);
      expect(query.apply(apps, {}).last.id, 'app.b');

      query.orderBy(SortField.version);
      expect(query.apply(apps, {}).first.id, 'app.b');

      query.orderBy(SortField.size);
      expect(query.apply(apps, {}).first.bytes, 850);
    });

    test('range selection works in both directions and survives filters', () {
      final selection = AppSelection();

      selection.check('app.c', apps);
      selection.check('app.a', apps, range: true);

      expect(selection.ids, {'app.a', 'app.b', 'app.c'});

      selection.filter(PackageFilter.system);
      selection.setAll(selection.query.apply(apps, selection.ids), false);

      expect(selection.ids, {'app.a', 'app.b'});

      selection.query.selectedOnly = true;
      selection.retain([apps.last]);

      expect(selection.query.selectedOnly, isFalse);
    });

    test('round trips package names, skips invalid lines and reports missing apps', () {
      final names = readPreset(
        '\ufeff# list\r\npackage:app.b\r\napp.a # note\napp.a\napp.d\napp.unknown\nbad;thing',
      );
      final selection = AppSelection();
      final missing = selection.loadPreset(names, apps);

      expect(names, {'app.b', 'app.a', 'app.d', 'app.unknown'});
      expect(readPreset(writePreset(names)), names);
      expect(missing, {'app.unknown'});
      expect(selection.query.selectedOnly, isTrue);
      expect(selection.query.apply(apps, selection.ids), hasLength(3));

      selection.loadPreset({'only.missing'}, apps);
      expect(selection.ids, {'app.b', 'app.a', 'app.d'});
    });
  });
}
