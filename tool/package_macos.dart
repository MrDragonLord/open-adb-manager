// Invoked by tool/package_macos.sh after compiling the Flutter frameworks on Linux.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

const _product = 'OpenADBManager';
const _bundle = 'Open ADB Manager.app';
const _architectures = ['arm64', 'x86_64'];

Future<void> main(List<String> arguments) async {
  if (!Platform.isLinux || arguments.length != 1) {
    throw ArgumentError('Run bash tool/package_macos.sh on x86-64 Linux.');
  }

  final frameworks = p.absolute(arguments.single);

  final version = _version();
  final temp = await Directory.systemTemp.createTemp('open-adb-mac-');
  final root = temp.path;
  final runner = '$root/runner';
  final release = '$root/release';
  final app = '$release/$_bundle';
  final engine = '$frameworks/FlutterMacOS.framework';
  final archive = 'open-adb-manager-${version.name}-macos-universal.zip';

  try {
    await _checkSlices('$engine/FlutterMacOS');
    await _checkSlices('$frameworks/App.framework/App');
    await _prepareRunner(runner, engine);
    await _buildHost(runner, app);
    await _embedFlutter(app, frameworks);
    await _writeResources(app, version);
    await _sign(app);
    await _run('python3', ['tool/macos/verify.py', app]);

    await _run('cp', ['LICENSE', 'docs/START.txt', release]);
    await _run('zip', ['-q', '-y', '-r', '$root/$archive', '.'], cwd: release);

    await Directory('dist').create(recursive: true);
    await File('$root/$archive').copy('dist/$archive');
    stdout.writeln('Built dist/$archive');
  } finally {
    await temp.delete(recursive: true);
  }
}

({String name, String number}) _version() {
  final source = File('pubspec.yaml').readAsStringSync();
  final match = RegExp(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)', multiLine: true).firstMatch(source);

  if (match == null) {
    throw const FormatException('Expected a version and build number in pubspec.yaml.');
  }

  return (name: match[1]!, number: match[2]!);
}

Future<void> _prepareRunner(String runner, String engine) async {
  final sources = '$runner/Sources';

  await Directory('$runner/Engine').create(recursive: true);
  await _run('cp', ['macos/xtool/xtool.yml', 'macos/xtool/Package.swift', runner]);
  await _run('cp', ['-R', 'macos/xtool/Sources', sources]);
  await _run('cp', ['-R', engine, '$runner/Engine/']);
  await File('macos/Flutter/GeneratedPluginRegistrant.swift').copy(
    '$sources/$_product/GeneratedPluginRegistrant.swift',
  );

  final config = File('.dart_tool/package_config.json').absolute;
  final json = jsonDecode(await config.readAsString()) as Map<String, Object?>;
  final packages = (json['packages']! as List<Object?>).cast<Map<String, Object?>>();

  for (final name in ['desktop_drop', 'file_selector_macos']) {
    final plugin = packages.singleWhere((entry) => entry['name'] == name);
    final location = config.uri.resolve(plugin['rootUri']! as String).toFilePath();

    await _run('cp', ['-R', '$location/macos/$name/Sources/$name', '$sources/']);
  }
}

Future<void> _buildHost(String runner, String app) async {
  final xtool = Platform.environment['XTOOL'] ?? 'xtool';
  final product = '$runner/xtool/$_product.app';
  final slices = <String>[];

  for (final cpu in _architectures) {
    await _run(xtool, [
      'dev',
      'build',
      '--triple',
      '$cpu-apple-macosx',
      '-c',
      'release',
    ], cwd: runner);

    final binary = await File('$product/Contents/MacOS/$_product').copy('$runner/$cpu');
    slices.add(binary.path);
  }

  await Directory(p.dirname(app)).create(recursive: true);
  await _run('cp', ['-R', product, app]);

  final executable = '$app/Contents/MacOS/$_product';
  await _run('lipo', ['-create', ...slices, '-output', executable]);
  await _run('chmod', ['755', executable]);
  await _checkSlices(executable);
}

Future<void> _checkSlices(String executable) async {
  await _run('lipo', [executable, '-verify_arch', ..._architectures]);
}

Future<void> _embedFlutter(String app, String frameworks) async {
  final target = '$app/Contents/Frameworks';
  await Directory(target).create(recursive: true);

  for (final name in ['App', 'FlutterMacOS']) {
    await _run('cp', ['-R', '$frameworks/$name.framework', '$target/']);
  }
}

Future<void> _writeResources(String app, ({String name, String number}) version) async {
  final contents = '$app/Contents';
  final resources = '$contents/Resources';
  final template = await File('macos/xtool/AppInfo.plist').readAsString();
  final info = template
      .replaceAll('APP_VERSION', version.name)
      .replaceAll('APP_BUILD', version.number);

  await File('$contents/Info.plist').writeAsString(info);
  await _run('cp', ['-R', 'macos/xtool/Resources/.', resources]);
  await File('$resources/AppIcon.icns').writeAsBytes(await _appIcon());
}

// Each ICNS entry contains a four-byte format identifier, its total length
// in network byte order and the matching PNG from the Flutter icon set.
Future<Uint8List> _appIcon() async {
  const icons = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';
  const sizes = {
    'icp4': 16,
    'icp5': 32,
    'icp6': 64,
    'ic07': 128,
    'ic08': 256,
    'ic09': 512,
    'ic10': 1024,
  };

  Uint8List chunk(String type, Uint8List data) {
    final header = ByteData(8);
    header.buffer.asUint8List().setAll(0, ascii.encode(type));
    header.setUint32(4, data.length + 8);

    return Uint8List.fromList([...header.buffer.asUint8List(), ...data]);
  }

  final data = BytesBuilder(copy: false);

  for (final entry in sizes.entries) {
    final image = File('$icons/app_icon_${entry.value}.png');
    data.add(chunk(entry.key, await image.readAsBytes()));
  }

  return chunk('icns', data.takeBytes());
}

Future<void> _sign(String app) async {
  await _run('rcodesign', ['sign', '--config-file', '/dev/null', app]);
}

Future<void> _run(String command, List<String> arguments, {String? cwd}) async {
  final process = await Process.start(
    command,
    arguments,
    workingDirectory: cwd,
    mode: ProcessStartMode.inheritStdio,
  );
  final code = await process.exitCode;

  if (code != 0) {
    throw ProcessException(command, arguments, 'Build step failed', code);
  }
}
