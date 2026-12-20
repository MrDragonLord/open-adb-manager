// Explicit, opt-in installation test for a disposable Android 13+ AVD.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:open_adb_manager/core/adb.dart';
import 'package:open_adb_manager/core/commands.dart';
import 'package:open_adb_manager/core/models.dart';
import 'package:open_adb_manager/core/packages.dart';
import 'package:path/path.dart' as p;

import 'android_sdk.dart';

const _package = 'org.openadb.manager.fixture';
const _permission = 'android.permission.POST_NOTIFICATIONS';

Future<File> _buildFixture(Directory temp) async {
  final unsigned = p.join(temp.path, 'unsigned.apk');
  final apk = File(p.join(temp.path, 'Test application.apk'));
  final key = p.join(temp.path, 'test.p12');
  final random = Random.secure();
  final password = base64UrlEncode(List.generate(24, (_) => random.nextInt(256)));
  final environment = {'FIXTURE_PASSWORD': password};

  await runTool(buildTool(Platform.isWindows ? 'aapt2.exe' : 'aapt2'), [
    'link',
    '-I',
    androidJar,
    '--manifest',
    'tool/fixture/AndroidManifest.xml',
    '-o',
    unsigned,
  ]);

  await runTool('keytool', [
    '-genkeypair',
    '-keyalg',
    'RSA',
    '-keystore',
    key,
    '-storepass:env',
    'FIXTURE_PASSWORD',
    '-alias',
    'fixture',
    '-dname',
    'CN=Local Emulator Fixture',
    '-validity',
    '1',
    '-noprompt',
  ], environment: environment);

  await runTool('java', [
    '-jar',
    buildTool(p.join('lib', 'apksigner.jar')),
    'sign',
    '--ks',
    key,
    '--ks-pass',
    'env:FIXTURE_PASSWORD',
    '--out',
    apk.path,
    unsigned,
  ], environment: environment);

  return apk;
}

void _verify(bool condition, String step) {
  if (!condition) {
    throw StateError(step);
  }

  stdout.writeln('OK  $step');
}

Future<void> _exercise(Phone phone, File apk, Directory temp) async {
  final app = (await phone.apps()).singleWhere((entry) => entry.id == _package);

  _verify(app.installed && !app.system && app.versionCode == '10', 'Identify installed APK');

  final sized = await phone.withBaseSizes([app]);

  _verify(sized.single.bytes == await apk.length(), 'Read APK size without a helper');

  final reader = await File('assets/device/catalog.dex').readAsBytes();
  final details = (await phone.readCatalog(reader))[_package];

  _verify(
    details != null &&
        details.name == 'ADB Manager Test' &&
        details.version == '1.0' &&
        details.bytes == await apk.length() &&
        details.icon != null,
    'Read catalog metadata',
  );

  for (final grant in [true, false]) {
    await phone.setPermission(_package, _permission, grant);

    final permissions = await phone.permissions(_package);

    _verify(
      permissions.any((entry) => entry.name == _permission && entry.granted == grant),
      grant ? 'Grant permission' : 'Revoke permission',
    );
  }

  for (final action in [PackageAction.disable, PackageAction.enable]) {
    await phone.act(action, _package);

    final changed = (await phone.apps()).singleWhere((entry) => entry.id == _package);

    _verify(changed.disabled == (action == PackageAction.disable), action.name);
  }

  final exported = await phone.exportPackage(app, temp.path);
  final second = await phone.exportPackage(app, temp.path);

  _verify(exported != second && File(exported).existsSync(), 'Preserve prior export');
  _verify(
    base64Encode(await File(exported).readAsBytes()) == base64Encode(await apk.readAsBytes()),
    'Export unchanged APK contents',
  );

  final set = p.join(temp.path, 'fixture.apks');

  await createSet([exported], set);
  await phone.act(PackageAction.stop, _package);
  await phone.act(PackageAction.clear, _package);
  await phone.act(PackageAction.uninstall, _package);

  _verify(
    !(await phone.apps()).any((entry) => entry.id == _package && entry.installed),
    'Stop, clear and uninstall',
  );

  await phone.installFile(set);

  _verify(
    (await phone.apps()).any((entry) => entry.id == _package && entry.installed),
    'Install from an exported APK set',
  );
}

Future<void> main(List<String> arguments) async {
  if (arguments.length != 1 || !RegExp(r'^emulator-\d+$').hasMatch(arguments.single)) {
    stderr.writeln('Usage: dart run tool/emulator_check.dart emulator-PORT');
    exitCode = 64;

    return;
  }

  final executable = resolveTool('adb');

  if (executable == null) {
    throw StateError('ADB not found');
  }

  final adb = Adb(ProcessRunner(executable));
  final target = (await adb.devices()).singleWhere(
    (device) => device.ready && device.serial == arguments.single,
  );
  final phone = await adb.attach(target);
  final emulated = await phone.shell(['getprop', 'ro.kernel.qemu']);
  final sdk = int.tryParse((await phone.information()).sdk) ?? 0;

  if (emulated != '1' || sdk < 33 || phone.user != 0) {
    throw StateError('Use a disposable Android 13+ virtual device with its owner profile.');
  }

  if ((await phone.apps()).any((entry) => entry.id == _package)) {
    throw StateError('The fixture package already exists. Use a clean virtual device.');
  }

  final temp = await Directory.systemTemp.createTemp('open-adb-manager-check-');

  try {
    final apk = await _buildFixture(temp);
    await phone.installFile(apk.path);

    try {
      await _exercise(phone, apk, temp);
    } finally {
      if ((await phone.apps()).any((entry) => entry.id == _package && entry.installed)) {
        await phone.act(PackageAction.uninstall, _package);
      }
    }
  } finally {
    await temp.delete(recursive: true);
  }
}
