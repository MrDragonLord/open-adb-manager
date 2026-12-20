import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_adb_manager/core/adb.dart';
import 'package:open_adb_manager/core/commands.dart';
import 'package:open_adb_manager/core/models.dart';
import 'package:open_adb_manager/core/packages.dart';
import 'package:path/path.dart' as p;

import 'support/runner.dart';

void main() {
  const device = Device('one', 'device');
  const app = AppEntry('org.example', versionCode: '12');
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('open-adb-packages-');
    addTearDown(() => temp.delete(recursive: true));
  });

  Future<String> createArchive(Map<String, List<int>> files) async {
    final archive = Archive();

    for (final entry in files.entries) {
      archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
    }

    final file = File(p.join(temp.path, 'input.apks'));

    await file.writeAsBytes(ZipEncoder().encode(archive));

    return file.path;
  }

  test('uses the last extension and accepts mixed case', () {
    expect(isInstaller('file.aPk'), isTrue);
    expect(isInstaller('file.apk.zip'), isFalse);
    expect(isInstaller('parts.XAPK'), isTrue);
    expect(isInstaller('parts.APKM'), isTrue);
    expect(isInstaller('app.apks'), isTrue);
  });

  test('flattens archive paths and only writes APK data into the staging folder', () async {
    final archive = await createArchive({
      '../../bad.apk': [1, 2],
      'nested/base.APK': [3, 4],
      'nested/manifest.json': [5],
      'nested/main.obb': [6],
    });
    final folder = await temp.createTemp('parts-');
    final parts = await extractSet(archive, folder.path);

    expect(parts.map(p.basename), ['part-0.apk', 'part-1.apk']);
    expect(parts.map(p.dirname), everyElement(folder.path));
    expect(await File(parts.first).readAsBytes(), [1, 2]);
    expect(await File(parts.last).readAsBytes(), [3, 4]);
  });

  test('rejects empty APKs and archives without packages', () async {
    final archive = await createArchive({
      'manifest.json': [1],
    });

    await expectLater(extractSet(archive, temp.path), throwsFormatException);

    final empty = await createArchive({'base.apk': []});

    await expectLater(extractSet(empty, temp.path), throwsFormatException);
  });

  test('round trips a split export and removes extracted files after installation', () async {
    final paths = <String>[];
    final runner = RecordingRunner((args) async {
      if (args[2] == 'shell') {
        return output('package:/data/base.apk\npackage:/data/split.apk');
      }

      if (args[2] == 'pull') {
        await File(args.last).writeAsString(args[3]);

        return output('pulled');
      }

      expect(args[2], 'install-multiple');

      paths.addAll(args.skip(6));

      expect(await File(paths.first).readAsString(), '/data/base.apk');
      expect(await File(paths.last).readAsString(), '/data/split.apk');

      return output('Success');
    });
    final phone = Phone(Adb(runner), device, 0);
    final file = await phone.exportPackage(app, temp.path);
    final second = await phone.exportPackage(app, temp.path);

    expect(p.basename(file), 'org.example-12.apks');
    expect(p.basename(second), 'org.example-12 (1).apks');
    expect(await phone.installFile(file), 'Success');
    expect(paths, hasLength(2));
    expect(File(paths.first).existsSync(), isFalse);
    expect(temp.listSync(), hasLength(2));
  });

  test('a failed pull leaves existing packages and no partial exports', () async {
    final existing = File(p.join(temp.path, 'org.example-12.apk'));
    await existing.writeAsString('old');

    final runner = RecordingRunner((args) {
      if (args[2] == 'shell') {
        return output('package:/data/base.apk');
      }

      return output('device disconnected', code: 1);
    });
    final phone = Phone(Adb(runner), device, 0);

    await expectLater(phone.exportPackage(app, temp.path), throwsA(isA<CommandError>()));
    expect(await existing.readAsString(), 'old');
    expect(temp.listSync(), hasLength(1));
  });
}
