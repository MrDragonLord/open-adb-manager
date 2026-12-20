import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import 'adb.dart';
import 'commands.dart';
import 'models.dart';

const installers = ['apk', 'apks', 'xapk', 'apkm'];

bool isInstaller(String path) =>
    installers.any((ext) => p.extension(path).toLowerCase() == '.$ext');

/// Reads a split set containing APKs for a single device. Never uses an archive
/// entry name as a path on the host. Android's installer validates the APKs.
Future<List<String>> extractSet(String path, String output) async {
  final stream = InputFileStream(path);

  try {
    final entries = ZipDecoder().decodeStream(stream, verify: true);
    final paths = <String>[];
    var bytes = 0;

    for (final entry in entries) {
      if (!entry.isFile || entry.isSymbolicLink || !entry.name.toLowerCase().endsWith('.apk')) {
        continue;
      }

      bytes += entry.size;

      if (entry.size <= 0 || bytes > 8 * 1024 * 1024 * 1024 || paths.length >= 1024) {
        throw const FormatException('Invalid APK set size');
      }

      final dest = p.join(output, 'part-${paths.length}.apk');
      final file = OutputFileStream(dest);

      try {
        entry.writeContent(file);
      } finally {
        await file.close();
      }

      if (await File(dest).length() != entry.size) {
        throw const FormatException('Incomplete APK');
      }

      paths.add(dest);
    }

    if (paths.isEmpty) {
      throw const FormatException('No APK files');
    }

    return paths;
  } finally {
    await stream.close();
  }
}

Future<void> createSet(List<String> paths, String output) async {
  final zip = ZipFileEncoder()..create(output, level: ZipFileEncoder.store);

  try {
    for (final path in paths) {
      await zip.addFile(File(path), p.basename(path), ZipFileEncoder.store);
    }
  } finally {
    await zip.close();
  }
}

extension PackageTransfer on Phone {
  Future<String> installFile(String path, {bool grant = false, bool downgrade = false}) async {
    if (!isInstaller(path)) {
      throw FormatException(path);
    }

    if (p.extension(path).toLowerCase() == '.apk') {
      return install([path], grant: grant, downgrade: downgrade);
    }

    final dir = await Directory.systemTemp.createTemp('open-adb-manager-install-');

    try {
      final paths = await Isolate.run(() => extractSet(path, dir.path));

      return await install(paths, grant: grant, downgrade: downgrade);
    } finally {
      await dir.delete(recursive: true);
    }
  }

  /// Pull into a private staging folder. Do not overwrite an existing backup.
  Future<String> exportPackage(AppEntry app, String directory) async {
    final paths = await packagePaths(app.id);
    final staging = await Directory(directory).createTemp('.open-adb-manager-');

    try {
      final files = <String>[];

      for (final path in paths) {
        final local = p.join(
          staging.path,
          files.isEmpty ? 'base.apk' : 'split-${files.length}.apk',
        );
        await adb(['pull', path, local], timeout: const Duration(minutes: 20));

        if (await File(local).length() == 0) {
          throw CommandError(path);
        }

        files.add(local);
      }

      final ext = files.length == 1 ? 'apk' : 'apks';
      final product = p.join(staging.path, 'backup.apks');

      if (files.length > 1) {
        await Isolate.run(() => createSet(files, product));
      }

      final source = File(files.length > 1 ? product : files.first);
      final stem = app.id + (app.versionCode.isEmpty ? '' : '-${app.versionCode}');

      for (var i = 0; ; i++) {
        final destination = File(p.join(directory, i == 0 ? '$stem.$ext' : '$stem ($i).$ext'));

        try {
          await destination.create(exclusive: true);
        } on PathExistsException {
          continue;
        }

        try {
          await source.rename(destination.path);
        } catch (_) {
          await destination.delete();
          rethrow;
        }

        return destination.path;
      }
    } finally {
      await staging.delete(recursive: true);
    }
  }
}
