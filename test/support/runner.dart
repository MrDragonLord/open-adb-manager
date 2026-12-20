import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:open_adb_manager/core/commands.dart';

typedef Invocation = ({List<String> args, String? input, Duration timeout});

Output output(String text, {int code = 0, String error = ''}) =>
    Output(code, Uint8List.fromList(utf8.encode(text)), error);

class RecordingRunner implements CommandRunner {
  RecordingRunner(this.respond);

  final FutureOr<Output> Function(List<String>) respond;
  final calls = <Invocation>[];

  @override
  Future<Output> run(
    List<String> args, {
    Duration timeout = const Duration(seconds: 25),
    String? input,
  }) async {
    calls.add((args: args, input: input, timeout: timeout));

    return respond(args);
  }
}
