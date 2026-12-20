import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'commands.dart';

enum CommandMode { shell, adb, fastboot, logcat }

enum LineKind { command, output, error, status }

typedef OutputLine = ({String text, LineKind kind});

/// Write the original logcat bytes before display filtering or line limits.
/// Backpressure from the file is propagated to the subprocess.
Stream<List<int>> recordOutput(
  Stream<List<int>> source,
  File destination, {
  required void Function(FileSystemException) onFailure,
}) async* {
  RandomAccessFile? writer;

  try {
    try {
      writer = await destination.open(mode: FileMode.write);
    } on FileSystemException catch (error) {
      onFailure(error);
    }

    var writable = writer != null;

    await for (final chunk in source) {
      if (writable) {
        try {
          await writer!.writeFrom(chunk);
        } on FileSystemException catch (error) {
          onFailure(error);
          writable = false;
        }
      }

      yield chunk;
    }
  } finally {
    try {
      await writer?.close();
    } on FileSystemException catch (error) {
      onFailure(error);
    }
  }
}

class Terminal extends ChangeNotifier {
  final lines = ListQueue<OutputLine>();
  final history = <String>[];

  Process? _process;
  Timer? _timer;
  bool _disposed = false;
  int _run = 0;
  bool busy = false;
  String? recording;

  void _emit(String message, LineKind kind) {
    if (_disposed) {
      return;
    }

    final text = message.length <= 16384 ? message : '${message.substring(0, 16384)}…';
    lines.add((text: text, kind: kind));

    if (lines.length > 5000) {
      lines.removeFirst();
    }

    _timer ??= Timer(const Duration(milliseconds: 100), _flush);
  }

  void _flush() {
    _timer?.cancel();
    _timer = null;

    if (!_disposed) {
      notifyListeners();
    }
  }

  void clear() {
    lines.clear();
    _flush();
  }

  void stop() {
    _run++;
    _process?.kill();
    _process = null;
    recording = null;
    busy = false;
    _flush();
  }

  Future<void> start({
    required String path,
    required List<String> arguments,
    required String display,
    required String exitLabel,
    String? historyItem,
    File? logFile,
  }) async {
    if (busy || _disposed) {
      return;
    }

    final run = ++_run;
    busy = true;
    recording = logFile?.path;

    if (historyItem != null && history.lastOrNull != historyItem) {
      history.add(historyItem);
    }

    _emit(display, LineKind.command);
    _flush();

    try {
      final process = await Process.start(path, arguments);

      if (run != _run || _disposed) {
        process.kill();

        return;
      }

      _process = process;
      final stream = logFile == null
          ? process.stdout
          : recordOutput(
              process.stdout,
              logFile,
              onFailure: (error) {
                if (run == _run) {
                  recording = null;
                  _emit(error.toString(), LineKind.error);
                }
              },
            );
      final output = _read(stream, run, LineKind.output);
      final errors = _read(process.stderr, run, LineKind.error);

      await process.stdin.close();
      final code = await process.exitCode;
      await Future.wait([output, errors]);

      if (run == _run) {
        _emit('$exitLabel $code', code == 0 ? LineKind.status : LineKind.error);
      }
    } catch (e) {
      if (run == _run) {
        _emit(e.toString(), LineKind.error);
      }
    } finally {
      if (run == _run) {
        _process = null;
        recording = null;
        busy = false;
        _flush();
      }
    }
  }

  Future<void> _read(Stream<List<int>> stream, int run, LineKind kind) async {
    final chunks = stream.transform(const Utf8Decoder(allowMalformed: true));
    final pending = StringBuffer();

    await for (final chunk in chunks) {
      if (_disposed || run != _run) {
        break;
      }

      final segments = chunk.split('\n');

      for (var i = 0; i < segments.length; i++) {
        pending.write(segments[i]);

        if (i < segments.length - 1 || pending.length > 16384) {
          _emit(pending.toString().trimRight(), kind);
          pending.clear();
        }
      }
    }

    if (pending.isNotEmpty && run == _run) {
      _emit(pending.toString(), kind);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}

/// Parse local protocol arguments without ever evaluating a host shell.
/// Device identifiers are supplied by the device picker.
List<String> consoleArguments(
  CommandMode mode,
  String command, {
  required String serial,
  String priority = 'I',
}) {
  final target = ['-s', serial];

  if (mode == CommandMode.shell) {
    return [...target, 'shell', command];
  }

  if (mode == CommandMode.logcat) {
    return [...target, 'logcat', '-T', '100', '-v', 'time', '*:$priority'];
  }

  final tokens = splitArguments(command);

  if (tokens.isNotEmpty && tokens.first == mode.name) {
    tokens.removeAt(0);
  }

  if (tokens.isEmpty || tokens.first.startsWith('-')) {
    throw const FormatException('target');
  }

  return [...target, ...tokens];
}
