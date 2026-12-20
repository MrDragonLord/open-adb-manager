import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'commands.dart';
import 'models.dart';

class Adb {
  Adb(this.runner);

  final CommandRunner runner;

  Future<String> command(
    List<String> args, {
    Duration timeout = const Duration(seconds: 25),
    String? input,
  }) async => (await runner.run(args, timeout: timeout, input: input)).checked().combined;

  Future<List<Device>> devices() async => Device.parse(
    (await runner.run(['devices', '-l'], timeout: const Duration(seconds: 12))).checked().text,
  );

  Future<List<String>> discover({required bool pairing}) async {
    final listing = await command(['mdns', 'services'], timeout: const Duration(seconds: 8));

    return wirelessServices(listing, pairing: pairing);
  }

  Future<String> wifi(String address, {String? code, bool disconnect = false}) async {
    if (!disconnect && splitEndpoint(address) == null) {
      throw const FormatException('host:port');
    }

    if (code != null && !RegExp(r'^\d{6}$').hasMatch(code)) {
      throw const FormatException('Pairing code');
    }

    final verb = disconnect
        ? 'disconnect'
        : code == null
        ? 'connect'
        : 'pair';
    // Keep pairing codes out of process arguments, history and diagnostics.
    String redact(String text) => code == null ? text : text.replaceAll(code, '••••••');

    final String result;

    try {
      result = redact(
        await command(
          [verb, address],
          input: code,
          timeout: const Duration(seconds: 40),
        ),
      );
    } on CommandError catch (error) {
      throw CommandError(redact(error.message));
    }

    if (RegExp(
      r'failed|cannot|unable|refused|error:|timed out|no such',
      caseSensitive: false,
    ).hasMatch(result)) {
      throw CommandError(result);
    }

    return result;
  }

  Future<Phone> attach(Device device) async {
    if (!device.ready) {
      throw CommandError(device.state);
    }

    final current = (await command(['-s', device.serial, 'shell', 'am get-current-user'])).trim();
    final user = int.tryParse(current);

    if (user == null || user < 0) {
      throw CommandError('Android user: $current');
    }

    return Phone(this, device, user);
  }
}

class Phone {
  Phone(this.client, this.device, this.user);

  final Adb client;
  final Device device;
  final int user;

  List<String> get target => ['-s', device.serial];

  List<String> get profile => ['--user', '$user'];

  Future<String> adb(List<String> args, {Duration timeout = const Duration(seconds: 25)}) =>
      client.command([...target, ...args], timeout: timeout);

  Future<String> raw(String command, {Duration timeout = const Duration(seconds: 25)}) async {
    final result = (await client.runner.run([
      ...target,
      'shell',
      command,
    ], timeout: timeout)).checked();
    final output = result.text;

    if (RegExp(
      r'^(?:Failure\b|Error:|Exception occurred|Security exception:|java\.lang\.|Unknown command:|Error type \d+)',
      multiLine: true,
      caseSensitive: false,
    ).hasMatch(result.combined)) {
      throw CommandError(result.combined);
    }

    return output;
  }

  Future<String> shell(List<String> args, {Duration timeout = const Duration(seconds: 25)}) =>
      raw(args.map(shellArg).join(' '), timeout: timeout);

  Future<DeviceInfo> information() async {
    final data = await raw(
      'getprop; cat /proc/meminfo; dumpsys battery; wm size; wm density; df -k /data',
    );

    return DeviceInfo.parse(data, user);
  }

  Future<List<AppEntry>> apps([Map<String, AppDetails> details = const {}]) async {
    Future<String> list(List<String> flags) =>
        shell(['pm', 'list', 'packages', ...flags, ...profile]);

    Future<String> packages() async {
      try {
        final output = await list(['-f', '-u', '--show-versioncode']);

        if (output.startsWith('package:')) {
          return output;
        }
      } on CommandError {
        // --show-versioncode is unavailable on some older builds.
      }

      return list(['-f', '-u']);
    }

    final data = await Future.wait([
      packages(),
      list([]),
      list(['-u', '-s']),
      list(['-d']),
    ]);

    if (!data[0].startsWith('package:') || !data[1].startsWith('package:')) {
      throw const CommandError('pm list packages');
    }

    return AppEntry.parse(
      packages: data[0],
      installed: data[1],
      system: data[2],
      disabled: data[3],
      details: details,
    );
  }

  /// Collect the base file sizes without copying anything onto the device.
  /// The optional catalog can later supply more accurate totals for split APKs.
  Future<List<AppEntry>> withBaseSizes(List<AppEntry> packages) async {
    final paths = packages
        .where((app) => app.bytes == 0 && app.path.startsWith('/'))
        .map((app) => app.path)
        .toSet()
        .toList();
    final sizes = <String, int>{};

    for (var start = 0; start < paths.length; start += 48) {
      final batch = paths.skip(start).take(48).map(shellArg).join(' ');
      final output = await raw("stat -c '%s %n' $batch 2>/dev/null || true");

      for (final line in const LineSplitter().convert(output)) {
        final separator = line.indexOf(' ');

        if (separator <= 0) {
          continue;
        }

        final bytes = int.tryParse(line.substring(0, separator));

        if (bytes != null) {
          sizes[line.substring(separator + 1)] = bytes;
        }
      }
    }

    return packages.map((app) {
      final bytes = sizes[app.path];

      if (bytes == null || app.bytes > 0) {
        return app;
      }

      return app.update(
        details: AppDetails(
          bytes: bytes,
          name: app.details.name,
          icon: app.icon,
          version: app.details.version,
        ),
      );
    }).toList();
  }

  Future<Map<String, AppDetails>> readCatalog(Uint8List dex) async {
    final folder = await Directory.systemTemp.createTemp('open-adb-manager-');
    final nonce = Random.secure();
    final suffix = List.generate(16, (_) => nonce.nextInt(16).toRadixString(16)).join();
    final remote = '/data/local/tmp/open-adb-manager-$suffix.dex';

    try {
      final local = await File(p.join(folder.path, 'catalog.dex')).writeAsBytes(dex);

      try {
        await adb(['push', local.path, remote]);
        await shell(['chmod', '444', remote]);
        final data = await raw(
          'CLASSPATH=$remote app_process /system/bin org.openadb.manager.Catalog',
          timeout: const Duration(minutes: 2),
        );
        final catalog = AppDetails.parse(data);

        if (catalog.isEmpty) {
          throw const CommandError('Catalog: empty response');
        }

        return catalog;
      } finally {
        await shell(['rm', '-f', remote]);
      }
    } finally {
      await folder.delete(recursive: true);
    }
  }

  Future<String> act(PackageAction action, String id, {bool keepData = false}) async {
    if (!validPackage(id)) {
      throw FormatException(id);
    }

    final args = switch (action) {
      PackageAction.disable => ['pm', 'disable-user', ...profile, id],
      PackageAction.enable => ['pm', 'enable', ...profile, id],
      PackageAction.uninstall => ['pm', 'uninstall', if (keepData) '-k', ...profile, id],
      PackageAction.restore => ['cmd', 'package', 'install-existing', ...profile, id],
      PackageAction.stop => ['am', 'force-stop', ...profile, id],
      PackageAction.clear => ['pm', 'clear', ...profile, id],
      PackageAction.details => [
        'am',
        'start',
        ...profile,
        '-a',
        'android.settings.APPLICATION_DETAILS_SETTINGS',
        '-d',
        'package:$id',
      ],
      PackageAction.launch => [
        'am',
        'start',
        ...profile,
        '-a',
        'android.intent.action.MAIN',
        '-c',
        'android.intent.category.LAUNCHER',
        '-p',
        id,
      ],
      PackageAction.export => throw ArgumentError('Use exportPackage'),
    };
    final result = await shell(args, timeout: const Duration(minutes: 1));

    final success = switch (action) {
      PackageAction.disable => RegExp(r'\bstate:\s+disabled(?:-user)?$').hasMatch(result),
      PackageAction.enable => RegExp(r'\bstate:\s+enabled$').hasMatch(result),
      PackageAction.uninstall || PackageAction.clear => _hasSuccess(result),
      PackageAction.restore =>
        result.endsWith('$id installed for user: $user') ||
            result.endsWith('$id installed for user $user') ||
            _hasSuccess(result),
      _ => true,
    };

    if (!success) {
      throw CommandError(result.isEmpty ? id : result);
    }

    return result;
  }

  Future<List<PermissionInfo>> permissions(String id) async {
    if (!validPackage(id)) {
      throw FormatException(id);
    }

    return PermissionInfo.parse(await shell(['dumpsys', 'package', id]), user);
  }

  Future<void> setPermission(String id, String name, bool grant) async {
    if (!validPackage(id) || !validPackage(name)) {
      throw FormatException('$id $name');
    }

    await shell(['pm', grant ? 'grant' : 'revoke', ...profile, id, name]);
  }

  Future<List<ProcessEntry>> processes() async =>
      ProcessEntry.parse(await shell(['ps', '-A', '-o', 'PID,USER,RSS,NAME']));

  Future<Uint8List> screenshot() async {
    final response = (await client.runner.run([...target, 'exec-out', 'screencap', '-p']))
        .checked();
    final bytes = response.bytes;

    if (bytes.length < 24 ||
        bytes[0] != 137 ||
        ascii.decode(bytes.sublist(1, 4), allowInvalid: true) != 'PNG') {
      throw const CommandError('screencap: invalid PNG');
    }

    return bytes;
  }

  Future<String> key(String key) => shell(['input', 'keyevent', 'KEYCODE_$key']);

  Future<void> record(String destination, int seconds) async {
    if (seconds < 1 || seconds > 180) {
      throw RangeError.range(seconds, 1, 180);
    }

    final id = DateTime.now().microsecondsSinceEpoch;
    final remote = '/data/local/tmp/open-adb-manager-$id.mp4';

    try {
      await shell(
        ['screenrecord', '--time-limit', '$seconds', remote],
        timeout: Duration(seconds: seconds + 20),
      );

      await adb(['pull', remote, destination], timeout: const Duration(minutes: 10));

      if (await File(destination).length() == 0) {
        throw const CommandError('screenrecord: empty file');
      }
    } finally {
      await shell(['rm', '-f', remote]);
    }
  }

  Future<String> reboot(String mode) => adb(['reboot', if (mode.isNotEmpty) mode]);

  Future<void> display({String? resolution, int? density, bool reset = false}) async {
    if (reset) {
      await shell(['wm', 'size', 'reset']);
      await shell(['wm', 'density', 'reset']);

      return;
    }

    if (resolution != null) {
      if (!RegExp(r'^[1-9]\d{2,4}x[1-9]\d{2,4}$').hasMatch(resolution)) {
        throw FormatException(resolution);
      }

      await shell(['wm', 'size', resolution]);
    }

    if (density != null) {
      await shell(['wm', 'density', '$density']);
    }
  }

  Future<Set<String>> hiddenIcons() async {
    final current = await shell(['settings', ...profile, 'get', 'secure', 'icon_blacklist']);

    return current == 'null' || current.isEmpty ? <String>{} : current.split(',').toSet();
  }

  Future<void> changeIcons(Set<String>? hidden) async {
    await shell([
      'settings',
      ...profile,
      hidden == null ? 'delete' : 'put',
      'secure',
      'icon_blacklist',
      if (hidden != null) hidden.join(','),
    ]);
  }

  Future<String> upload(String path, String directory) async {
    if (!directory.startsWith('/') || directory.contains('\u0000')) {
      throw FormatException(directory);
    }

    final dest = p.posix.join(directory, p.basename(path));

    return adb(['push', path, dest], timeout: const Duration(minutes: 20));
  }

  Future<String> install(List<String> paths, {bool grant = false, bool downgrade = false}) async {
    if (paths.isEmpty) {
      throw const FormatException('APK');
    }

    final result = await adb([
      paths.length > 1 ? 'install-multiple' : 'install',
      '-r',
      ...profile,
      if (grant) '-g',
      if (downgrade) '-d',
      ...paths,
    ], timeout: const Duration(minutes: 20));

    if (!_hasSuccess(result)) {
      throw CommandError(result);
    }

    return result;
  }

  Future<List<String>> packagePaths(String id) async {
    if (!validPackage(id)) {
      throw FormatException(id);
    }

    final output = await shell(['pm', 'path', ...profile, id]);
    final paths = const LineSplitter()
        .convert(output)
        .where((line) => line.startsWith('package:/'))
        .map((line) => line.substring(8).trim())
        .where((path) => path.endsWith('.apk'))
        .toList();

    if (paths.isEmpty) {
      throw CommandError('pm path: $id');
    }

    return paths;
  }
}

bool _hasSuccess(String output) =>
    RegExp(r'^Success\s*$', multiLine: true).hasMatch(output) &&
    !RegExp(r'^(?:Failure\b|Error:)', multiLine: true).hasMatch(output);
