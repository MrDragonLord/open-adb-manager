// Run with dart run tool/build_catalog.dart. Uses the locally installed Android SDK.
import 'dart:io';

import 'package:path/path.dart' as p;

import 'android_sdk.dart';

Future<void> main() async {
  final android = androidJar;
  final d8 = buildTool(p.join('lib', 'd8.jar'));
  final output = await Directory.systemTemp.createTemp('open-adb-manager-');

  try {
    await runTool('javac', [
      '-encoding',
      'UTF-8',
      '-g:none',
      '-source',
      '8',
      '-target',
      '8',
      '-Xlint:all,-options',
      '-Werror',
      '-classpath',
      android,
      '-d',
      output.path,
      'device/src/org/openadb/manager/Catalog.java',
    ]);
    await runTool('java', [
      '-cp',
      d8,
      'com.android.tools.r8.D8',
      '--release',
      '--min-api',
      '24',
      '--lib',
      android,
      '--output',
      output.path,
      p.join(output.path, 'org', 'openadb', 'manager', 'Catalog.class'),
    ]);
    await Directory('assets/device').create(recursive: true);
    final result = await File(p.join(output.path, 'classes.dex')).copy('assets/device/catalog.dex');
    stdout.writeln('Built ${result.path} (${await result.length()} bytes)');
  } finally {
    await output.delete(recursive: true);
  }
}
