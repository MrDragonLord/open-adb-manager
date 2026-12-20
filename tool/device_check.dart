import 'dart:io';

import 'package:open_adb_manager/core/adb.dart';
import 'package:open_adb_manager/core/commands.dart';

/// Exercises only read operations against one explicitly chosen device.
Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('Usage: dart run tool/device_check.dart SERIAL');
    exitCode = 64;

    return;
  }

  final executable = resolveTool('adb');

  if (executable == null) {
    throw StateError('ADB not found');
  }

  final adb = Adb(ProcessRunner(executable));
  final target = (await adb.devices()).singleWhere((d) => d.ready && d.serial == args.single);
  final phone = await adb.attach(target);
  final info = await phone.information();
  final apps = await phone.withBaseSizes(await phone.apps());
  final processes = await phone.processes();

  if (apps.isEmpty || info.release.isEmpty || processes.isEmpty) {
    throw StateError('Incomplete data');
  }

  stdout.writeln(
    'Android ${info.release}, user ${info.user}, ${info.resolution} '
    '${info.density} dpi, ${info.battery}%',
  );
  stdout.writeln(
    '${apps.length} packages, ${apps.where((a) => a.system).length} system, '
    '${apps.where((a) => !a.installed).length} removed, ${processes.length} processes',
  );
  stdout.writeln(
    'RAM ${info.memoryUsed}/${info.memoryTotal}, data ${info.diskUsed}/${info.diskTotal}',
  );
  stdout.writeln('Readable base APK sizes: ${apps.where((app) => app.bytes > 0).length}');
}
