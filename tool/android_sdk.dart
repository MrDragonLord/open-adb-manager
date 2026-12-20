import 'dart:io';

import 'package:path/path.dart' as p;

/// Resolve a local SDK without downloading or installing anything.
String sdkFile(String folder, String relative, String variable) {
  final env = Platform.environment;
  final sdk = env['ANDROID_SDK_ROOT'] ?? env['ANDROID_HOME'];

  if (sdk == null) {
    throw StateError('Set ANDROID_SDK_ROOT or ANDROID_HOME.');
  }

  final pinned = env[variable];
  final paths =
      Directory(p.join(sdk, folder))
          .listSync()
          .whereType<Directory>()
          .where((dir) => pinned == null || p.basename(dir.path) == pinned)
          .map((dir) => p.join(dir.path, relative))
          .where((path) => File(path).existsSync())
          .toList()
        ..sort();

  if (paths.isEmpty) {
    throw StateError('Missing $folder/$relative');
  }

  return paths.last;
}

String get androidJar => sdkFile('platforms', 'android.jar', 'CATALOG_PLATFORM');

String buildTool(String relative) => sdkFile('build-tools', relative, 'CATALOG_BUILD_TOOLS');

Future<void> runTool(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
}) async {
  final result = await Process.run(executable, arguments, environment: environment);

  if (result.exitCode != 0) {
    throw StateError('${result.stdout}\n${result.stderr}');
  }
}
