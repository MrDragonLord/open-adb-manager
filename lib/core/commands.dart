import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

class CommandError implements Exception {
  const CommandError(this.message);

  final String message;

  @override
  String toString() => message;
}

String? resolveTool(String name, [String override = '']) {
  final env = Platform.environment;
  final exe = Platform.isWindows ? '$name.exe' : name;

  if (override.trim().isNotEmpty) {
    final path = override.trim();

    return p.isAbsolute(path) && File(path).existsSync() ? path : null;
  }

  final home = env['HOME'] ?? env['USERPROFILE'] ?? '';
  final paths = <String>{
    if (name == 'adb') ...[
      for (final key in ['ANDROID_SDK_ROOT', 'ANDROID_HOME'])
        if (env[key]?.isNotEmpty ?? false) p.join(env[key]!, 'platform-tools'),
      if (Platform.isWindows && env['LOCALAPPDATA'] != null)
        p.join(env['LOCALAPPDATA']!, 'Android', 'Sdk', 'platform-tools'),
      if (Platform.isMacOS) p.join(home, 'Library', 'Android', 'sdk', 'platform-tools'),
      if (Platform.isLinux) p.join(home, 'Android', 'Sdk', 'platform-tools'),
    ],
    ...(env['PATH'] ?? '').split(Platform.isWindows ? ';' : ':').map((s) => s.replaceAll('"', '')),
    if (!Platform.isWindows) ...['/opt/homebrew/bin', '/usr/local/bin', '/usr/bin'],
    p.join(p.dirname(Platform.resolvedExecutable), 'platform-tools'),
    p.dirname(Platform.resolvedExecutable),
  };

  for (final dir in paths) {
    if (!p.isAbsolute(dir)) {
      continue;
    }

    final path = p.join(dir, exe);

    if (File(path).existsSync()) {
      return path;
    }
  }

  return null;
}

class Output {
  const Output(this.code, this.bytes, this.stderr);

  final int code;
  final Uint8List bytes;
  final String stderr;

  String get text => utf8.decode(bytes, allowMalformed: true).trim();

  String get combined => [text, stderr.trim()].where((s) => s.isNotEmpty).join('\n');

  Output checked() {
    if (code != 0) {
      throw CommandError(combined.isEmpty ? 'Exit $code' : combined);
    }

    return this;
  }
}

abstract interface class CommandRunner {
  Future<Output> run(List<String> args, {Duration timeout, String? input});
}

class ProcessRunner implements CommandRunner {
  ProcessRunner(this.executable);

  final String executable;
  final _active = <Process>{};

  @override
  Future<Output> run(
    List<String> args, {
    Duration timeout = const Duration(seconds: 25),
    String? input,
  }) async {
    final proc = await Process.start(executable, args);
    _active.add(proc);
    final timer = Timer(timeout, proc.kill);

    try {
      final stdout = _collect(proc.stdout, 64 * 1024 * 1024, proc);
      final stderr = _collect(proc.stderr, 1024 * 1024, proc);

      if (input != null) {
        proc.stdin.writeln(input);
      }

      final results = await Future.wait<Object?>([
        proc.exitCode,
        stdout,
        stderr,
        proc.stdin.close(),
      ]);

      if (!timer.isActive) {
        throw TimeoutException(p.basename(executable), timeout);
      }

      return Output(
        results[0]! as int,
        results[1]! as Uint8List,
        utf8.decode(results[2]! as Uint8List, allowMalformed: true),
      );
    } finally {
      timer.cancel();
      _active.remove(proc);
    }
  }

  Future<Uint8List> _collect(Stream<List<int>> stream, int limit, Process proc) async {
    final data = BytesBuilder(copy: false);

    await for (final bytes in stream) {
      if (data.length + bytes.length > limit) {
        proc.kill();
        throw const CommandError('Output too large to display.');
      }

      data.add(bytes);
    }

    return data.takeBytes();
  }

  void cancel() {
    for (final p in _active) {
      p.kill();
    }
  }
}

// ADB joins shell arguments before the Android shell sees them. Quote each
// remote argument separately. Never run a command via the host shell.
String shellArg(String arg) => "'${arg.replaceAll("'", "'\\''")}'";

String endpoint(String host, String port) {
  final address = host.trim();
  final n = int.tryParse(port.trim());

  if (n == null || n < 1 || n > 65535 || address.isEmpty || address.length > 253) {
    throw const FormatException('host:port');
  }

  final unwrapped = address.startsWith('[') && address.endsWith(']')
      ? address.substring(1, address.length - 1)
      : address;

  if (InternetAddress.tryParse(unwrapped)?.type == InternetAddressType.IPv6) {
    return '[$unwrapped]:$n';
  }

  if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]*$').hasMatch(address) ||
      (RegExp(r'^[0-9.]+$').hasMatch(address) && InternetAddress.tryParse(address) == null)) {
    throw const FormatException('host:port');
  }

  return '$address:$n';
}

/// Read an ADB address as copied from Android's wireless debugging screen.
({String host, String port})? splitEndpoint(String input) {
  final value = input.trim();
  final colon = value.lastIndexOf(':');

  if (colon < 1 || (value.indexOf(':') != colon && !value.startsWith('['))) {
    return null;
  }

  final host = value.substring(0, colon);
  final port = value.substring(colon + 1);

  try {
    endpoint(host, port);

    return (host: host, port: port);
  } on FormatException {
    return null;
  }
}

/// Only accept the service type matching the current step. The connection
/// and pairing services advertise different ports for the same device.
List<String> wirelessServices(String listing, {required bool pairing}) {
  final addresses = <String>{};

  for (final line in const LineSplitter().convert(listing)) {
    final fields = line.trim().split(RegExp(r'\s+'));

    if (fields.length < 3) {
      continue;
    }

    final type = fields[1].replaceFirst(RegExp(r'\.$'), '');
    final relevant = pairing
        ? type == '_adb-tls-pairing._tcp'
        : type == '_adb-tls-connect._tcp' || type == '_adb._tcp';

    if (relevant) {
      final parts = splitEndpoint(fields[2]);

      if (parts != null) {
        addresses.add(endpoint(parts.host, parts.port));
      }
    }
  }

  return addresses.toList()..sort();
}

/// Tokenizes local ADB arguments without expansion of variables or shell syntax.
List<String> splitArguments(String input) {
  final args = <String>[];
  final buffer = StringBuffer();
  String? quote;
  var started = false;

  for (var i = 0; i < input.length; i++) {
    final char = input[i];

    if (char == '\\' && i + 1 < input.length && input[i + 1] == quote) {
      buffer.write(input[++i]);
    } else if (quote != null) {
      if (char == quote) {
        quote = null;
      } else {
        buffer.write(char);
      }
    } else if (char == '"' || char == "'") {
      quote = char;
      started = true;
    } else if (char.trim().isEmpty) {
      if (started) {
        args.add(buffer.toString());
        buffer.clear();
        started = false;
      }
    } else {
      buffer.write(char);
      started = true;
    }
  }

  if (quote != null) {
    throw FormatException('Unclosed $quote');
  }

  if (started) {
    args.add(buffer.toString());
  }

  return args;
}
