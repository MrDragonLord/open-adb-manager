import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'packages.dart';

bool isInstallList(String path) => p.extension(path).toLowerCase() == '.apklist';

/// One portable path per line, relative to the list's directory. The list
/// contains no switches. Installing, granting permissions and downgrading
/// always require a choice in the current dialog.
class InstallList {
  const InstallList(this.files, this.missing);

  final List<String> files;
  final List<String> missing;

  static void _validate(String name) {
    final parts = name.split('/');

    if (!isInstaller(name) ||
        name.contains(RegExp(r'[:\\\x00-\x1f]')) ||
        parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw FormatException(name);
    }
  }

  static Future<InstallList> read(File list) async {
    final root = await list.parent.resolveSymbolicLinks();
    final paths = <String>{};
    final missing = <String>{};
    final lines = list.openRead().transform(utf8.decoder).transform(const LineSplitter());

    await for (final name in lines) {
      if (name.trim().isEmpty) {
        continue;
      }

      _validate(name);
      final file = File(p.joinAll([root, ...name.split('/')]));

      if (!file.existsSync()) {
        missing.add(name);
        continue;
      }

      final target = await file.resolveSymbolicLinks();

      if (!p.isWithin(root, target) || !isInstaller(target)) {
        throw FormatException(name);
      }

      paths.add(target);
    }

    if (paths.isEmpty && missing.isEmpty) {
      throw const FormatException();
    }

    return InstallList(paths.toList(), missing.toList());
  }

  static Future<void> save(File list, List<String> files) async {
    if (!isInstallList(list.path) || files.isEmpty || Link(list.path).existsSync()) {
      throw const FormatException();
    }

    final root = await list.parent.resolveSymbolicLinks();
    final entries = <String>{};

    for (final path in files) {
      final target = await File(path).resolveSymbolicLinks();

      if (!p.isWithin(root, target)) {
        throw FormatException(path);
      }

      final name = p.split(p.relative(target, from: root)).join('/');
      _validate(name);
      entries.add(name);
    }

    await list.writeAsString('${entries.join('\n')}\n', flush: true);
  }
}
