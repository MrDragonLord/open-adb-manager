import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_adb_manager/core/commands.dart';
import 'package:open_adb_manager/core/terminal.dart';

void main() {
  test('file recording preserves raw output beyond the console history', () async {
    final folder = await Directory.systemTemp.createTemp('adb-logs-');
    addTearDown(() => folder.delete(recursive: true));

    final destination = File('${folder.path}/output.log');
    final bytes = utf8.encode(List.filled(5100, 'строка\r\n').join());
    final source = Stream<List<int>>.fromIterable([bytes.sublist(0, 3), bytes.sublist(3)]);
    final chunks = await recordOutput(
      source,
      destination,
      onFailure: (error) => fail(error.toString()),
    ).toList();

    expect(await destination.readAsBytes(), bytes);
    expect(chunks.expand((chunk) => chunk), bytes);
  });

  test('recording failures leave live output readable', () async {
    final folder = await Directory.systemTemp.createTemp('adb-logs-');
    addTearDown(() => folder.delete(recursive: true));
    final errors = <FileSystemException>[];
    final failed = File('${folder.path}/missing/log.txt');
    final output = recordOutput(
      Stream.value(utf8.encode('visible')),
      failed,
      onFailure: errors.add,
    );

    expect(await utf8.decodeStream(output), 'visible');
    expect(errors, hasLength(1));
  });

  test('preserves quoted local paths, empty arguments and literal shell characters', () {
    const input = r'''push "C:\Folder A\pkg.apk" '/data/local/tmp/a file.apk' "" $HOME *.apk''';

    expect(splitArguments(input), [
      'push',
      r'C:\Folder A\pkg.apk',
      '/data/local/tmp/a file.apk',
      '',
      r'$HOME',
      '*.apk',
    ]);
    expect(() => splitArguments('"unfinished'), throwsFormatException);
  });

  test('keeps shell input in one remote argument', () {
    const command = 'getprop | grep build';

    expect(
      consoleArguments(CommandMode.shell, command, serial: 'USB1'),
      ['-s', 'USB1', 'shell', command],
    );
  });

  test('parses optional tool prefixes and prevents accidental serial overrides', () {
    expect(
      consoleArguments(CommandMode.adb, 'adb pull "/a b" out', serial: 'A'),
      ['-s', 'A', 'pull', '/a b', 'out'],
    );
    expect(
      consoleArguments(CommandMode.fastboot, 'fastboot getvar product', serial: 'B'),
      ['-s', 'B', 'getvar', 'product'],
    );

    for (final input in ['adb', '-s B shell', 'adb -d shell', 'adb -H elsewhere devices']) {
      expect(() => consoleArguments(CommandMode.adb, input, serial: 'A'), throwsFormatException);
    }
  });

  test('starts logcat on the chosen device and priority', () {
    final args = consoleArguments(CommandMode.logcat, '', serial: 'USB2', priority: 'W');

    expect(args, ['-s', 'USB2', 'logcat', '-T', '100', '-v', 'time', '*:W']);
  });
}
