import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_adb_manager/core/install_list.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late File list;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('adb-install-list-');
    list = File(p.join(root.path, 'queue.apklist'));
  });

  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('round trip keeps installer order, subfolders and Unicode without absolute paths', () async {
    final first = await File(p.join(root.path, 'Плеер 2.apk')).create();
    final second = await File(p.join(root.path, 'split', 'base.APKS')).create(recursive: true);

    await InstallList.save(list, [first.path, second.path, first.path]);

    expect(await list.readAsString(), 'Плеер 2.apk\nsplit/base.APKS\n');

    final result = await InstallList.read(list);

    expect(result.files, [await first.resolveSymbolicLinks(), await second.resolveSymbolicLinks()]);
    expect(result.missing, isEmpty);
  });

  test('missing files are reported without changing the saved list', () async {
    await list.writeAsString('old.xapk\r\n\r\nold.xapk\r\nold.apkm\r\n');

    final result = await InstallList.read(list);

    expect(result.files, isEmpty);
    expect(result.missing, ['old.xapk', 'old.apkm']);
  });

  test('refuses absolute paths, traversal, extra switches and nested lists', () async {
    for (final entry in [
      '/tmp/a.apk',
      '../private/a.apk',
      'sub/../../a.apk',
      r'C:\path\a.apk',
      r'\\server\share\a.apk',
      '--grant',
      'queue.apklist',
      '\n',
      'a.apk:stream.apk',
      'a.apk\x00b.apk',
    ]) {
      await list.writeAsString(entry);

      await expectLater(InstallList.read(list), throwsFormatException, reason: entry);
    }
  });

  test('a rejected save leaves an existing installer and preset intact', () async {
    final file = await File(p.join(root.path, 'main.apk')).writeAsString('apk');
    final nested = await Directory(p.join(root.path, 'lists')).create();
    final preset = await File(p.join(nested.path, 'old.apklist')).writeAsString('old');

    await expectLater(InstallList.save(preset, [file.path]), throwsFormatException);
    await expectLater(InstallList.save(file, [file.path]), throwsFormatException);

    expect(await file.readAsString(), 'apk');
    expect(await preset.readAsString(), 'old');
  });

  test('an installer symlink cannot point outside the list directory', () async {
    final directory = await Directory(p.join(root.path, 'nested')).create();
    final target = await File(p.join(root.path, 'outside.apk')).create();
    final linked = Link(p.join(directory.path, 'linked.apk'));
    final manifest = File(p.join(directory.path, 'entry.apklist'));

    await linked.create(target.path);
    await manifest.writeAsString('linked.apk\n');

    await expectLater(InstallList.read(manifest), throwsFormatException);
  }, skip: Platform.isWindows);
}
