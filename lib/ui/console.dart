import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../core/commands.dart';
import '../core/models.dart';
import '../core/terminal.dart';
import 'kit.dart';

class ConsoleView extends StatefulWidget {
  const ConsoleView({super.key});

  @override
  State<ConsoleView> createState() => _ConsoleViewState();
}

class _ConsoleViewState extends State<ConsoleView> {
  final _terminal = Terminal();
  final _command = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();

  CommandMode _mode = CommandMode.shell;
  String _priority = 'I';
  String _query = '';
  String? _fastboot;
  List<String> _targets = [];
  Device? _previous;
  int _position = 0;
  bool _follow = true;
  bool _expanded = false;

  bool get _logs => _mode == CommandMode.logcat;

  @override
  void initState() {
    super.initState();
    _terminal.addListener(_updated);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final device = context.deck.device;

    if (_previous != device) {
      _previous = device;

      if (_terminal.busy && _mode != CommandMode.fastboot) {
        _terminal.stop();
      }
    }
  }

  @override
  void dispose() {
    _terminal
      ..removeListener(_updated)
      ..dispose();

    _command.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _updated() {
    if (!mounted) {
      return;
    }

    setState(() {});

    if (_follow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    }
  }

  void _history(int delta) {
    final history = _terminal.history;
    _position = (_position + delta).clamp(0, history.length);
    _setCommand(_position == history.length ? '' : history[_position]);
  }

  void _setCommand(String value) {
    _command.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );

    _focus.requestFocus();
  }

  String? _fastbootPath() {
    final adb = context.deck.adbPath;

    if (adb != null) {
      final name = Platform.isWindows ? 'fastboot.exe' : 'fastboot';
      final sibling = p.join(p.dirname(adb), name);

      if (File(sibling).existsSync()) {
        return sibling;
      }
    }

    return resolveTool('fastboot');
  }

  Future<void> _findBootloaders() async {
    final deck = context.deck;
    final path = _fastbootPath();

    if (path == null) {
      deck.fail(context.s.fastbootMissing);

      return;
    }

    try {
      final output = (await ProcessRunner(path).run(['devices'])).checked().text;
      final devices = const LineSplitter()
          .convert(output)
          .where((line) => line.trim().endsWith('fastboot'))
          .map((line) => line.trim().split(RegExp(r'\s+')).first)
          .toList();

      if (mounted) {
        setState(() {
          _targets = devices;
          _fastboot = devices.firstOrNull;
        });
      }
    } catch (e) {
      deck.fail(e);
    }
  }

  String _modeName(CommandMode mode) => switch (mode) {
    CommandMode.shell => 'Shell',
    CommandMode.adb => 'ADB',
    CommandMode.fastboot => 'Fastboot',
    CommandMode.logcat => 'Logcat',
  };

  Future<void> _run({bool record = false}) async {
    final deck = context.deck;
    final s = context.s;
    final command = _command.text.trim();
    final boot = _mode == CommandMode.fastboot;
    final path = boot ? _fastbootPath() : deck.adbPath;
    final serial = boot ? _fastboot : deck.phone?.device.serial;

    if (_terminal.busy || (!_logs && command.isEmpty)) {
      return;
    }

    if (serial == null || path == null) {
      toast(context, boot ? s.fastbootHint : s.noDevice);

      return;
    }

    try {
      File? destination;

      if (record && _logs) {
        final file = await getSaveLocation(
          suggestedName: 'logcat-${DateTime.now().millisecondsSinceEpoch}.log',
          acceptedTypeGroups: [
            const XTypeGroup(label: 'Logcat', extensions: ['log', 'txt']),
          ],
        );

        if (file == null || !mounted) {
          return;
        }

        if (deck.phone?.device.serial != serial || deck.adbPath != path || !_logs) {
          deck.fail(s.changedDevice);

          return;
        }

        destination = File(file.path);
      }

      final args = consoleArguments(_mode, command, serial: serial, priority: _priority);
      final content = _logs ? 'logcat  *:$_priority' : command;
      final future = _terminal.start(
        path: path,
        arguments: args,
        display: '[$serial]  ${_modeName(_mode)} › $content',
        exitLabel: s.exitCode,
        historyItem: _logs ? null : command,
        logFile: destination,
      );

      _position = _terminal.history.length;

      if (!_logs) {
        _command.clear();
      }

      await future;

      if (mounted && deck.workspace == Workspace.console && !_logs) {
        _focus.requestFocus();
      }
    } on FormatException {
      if (mounted) {
        toast(context, s.adbTarget);
      }
    } catch (e) {
      if (mounted) {
        deck.fail(e);
      }
    }
  }

  Future<void> _save(String text) async {
    try {
      final file = await getSaveLocation(
        suggestedName: 'open-adb-manager-console.txt',
        acceptedTypeGroups: [
          const XTypeGroup(label: 'TXT', extensions: ['txt', 'log']),
        ],
      );

      if (file != null) {
        await File(file.path).writeAsString(text);

        if (mounted) {
          toast(context, file.path);
        }
      }
    } catch (e) {
      if (mounted) {
        context.deck.fail(e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final c = context.colors;
    final s = context.s;
    final boot = _mode == CommandMode.fastboot;
    final running = _terminal.busy;
    final entries = _query.isEmpty
        ? _terminal.lines.toList(growable: false)
        : _terminal.lines.where((line) => line.text.toLowerCase().contains(_query)).toList();
    final narrow = MediaQuery.sizeOf(context).width < 1020;

    String text() => entries.map((line) => line.text).join('\n');

    return Row(
      children: [
        Expanded(
          child: Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 137,
                        child: Choice<CommandMode>(
                          enabled: !running,
                          value: _mode,
                          name: _modeName,
                          values: CommandMode.values,
                          onChanged: (value) {
                            _command.clear();

                            setState(() => _mode = value);

                            if (value == CommandMode.fastboot) {
                              unawaited(_findBootloaders());
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextField(
                          onChanged: (value) => setState(() => _query = value.toLowerCase()),
                          decoration: InputDecoration(
                            hintText: s.filterLog,
                            prefixIcon: const Icon(LucideIcons.search, size: 16),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconAction(
                        LucideIcons.arrowDownToLine,
                        s.follow,
                        () => setState(() => _follow = !_follow),
                        color: _follow ? c.accent : c.soft,
                      ),
                      IconAction(LucideIcons.copy, s.copy, () => unawaited(copy(context, text()))),
                      IconAction(LucideIcons.save, s.saveLog, () => unawaited(_save(text()))),
                      IconAction(LucideIcons.trash2, s.clear, _terminal.clear),
                      IconAction(
                        _expanded ? LucideIcons.minimize2 : LucideIcons.maximize2,
                        _expanded ? s.minimize : s.fullscreen,
                        () => setState(() => _expanded = !_expanded),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Expanded(
                  child: ColoredBox(
                    color: c.dark ? const Color(0xff0a0e14) : c.layer,
                    child: entries.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(LucideIcons.squareTerminal, color: c.accent, size: 36),
                                const SizedBox(height: 12),
                                Text(_query.isEmpty ? s.emptyLog : s.noResults),
                                const SizedBox(height: 6),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 25),
                                  child: Text(
                                    _logs
                                        ? s.logTip
                                        : boot
                                        ? s.fastbootHint
                                        : s.consoleTip,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: c.muted),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : SelectionArea(
                            child: ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.all(16),
                              itemCount: entries.length,
                              itemBuilder: (context, index) {
                                final line = entries[index];
                                final ink = switch (line.kind) {
                                  LineKind.output => c.text,
                                  LineKind.error => c.danger,
                                  LineKind.command => c.accent,
                                  LineKind.status => c.muted,
                                };

                                return Padding(
                                  padding: EdgeInsets.only(
                                    top: line.kind == LineKind.command ? 8 : 0,
                                  ),
                                  child: Text(
                                    line.text,
                                    style: TextStyle(
                                      height: 1.5,
                                      fontSize: 13,
                                      color: ink,
                                      fontFamily: 'JetBrains Mono',
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                  ),
                ),
                const Divider(),
                if (boot)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Choice<String>(
                            enabled: !running,
                            values: _targets,
                            value: _fastboot,
                            placeholder: s.fastbootHint,
                            name: (value) => value,
                            onChanged: (value) => setState(() => _fastboot = value),
                          ),
                        ),
                        IconAction(
                          LucideIcons.refreshCw,
                          s.refresh,
                          running ? null : _findBootloaders,
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      if (_logs) ...[
                        Text(s.priority),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Choice<String>(
                            values: const ['V', 'D', 'I', 'W', 'E', 'F'],
                            name: (value) => value,
                            value: _priority,
                            enabled: !running,
                            onChanged: (value) => setState(() => _priority = value),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (_terminal.recording case final String path)
                          Tooltip(
                            message: path,
                            child: Icon(LucideIcons.circleDot, size: 19, color: c.danger),
                          )
                        else if (!running)
                          IconAction(
                            LucideIcons.fileDown,
                            s.recordLog,
                            () => unawaited(_run(record: true)),
                          ),
                      ] else ...[
                        Expanded(
                          child: Focus(
                            onKeyEvent: (_, event) {
                              if (event is! KeyDownEvent) {
                                return KeyEventResult.ignored;
                              }

                              if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                                _history(-1);

                                return KeyEventResult.handled;
                              }

                              if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                                _history(1);

                                return KeyEventResult.handled;
                              }

                              return KeyEventResult.ignored;
                            },
                            child: TextField(
                              controller: _command,
                              focusNode: _focus,
                              readOnly: running,
                              onSubmitted: (_) => unawaited(_run()),
                              decoration: InputDecoration(
                                prefixIcon: Icon(LucideIcons.chevronRight, color: c.accent),
                                hintText: _mode == CommandMode.shell
                                    ? s.shellHelp
                                    : boot
                                    ? s.command
                                    : s.adbHelp,
                              ),
                            ),
                          ),
                        ),
                        IconAction(
                          LucideIcons.star,
                          s.addFavorite,
                          () {
                            final command = _command.text.trim();
                            final favorites = deck.preferences.favorites;

                            if (command.isNotEmpty && !favorites.contains(command)) {
                              favorites.add(command);
                              deck.saveSettings();
                              toast(context, s.done);
                            }
                          },
                        ),
                      ],
                      const SizedBox(width: 8),
                      DeckButton(
                        running
                            ? s.stop
                            : _logs
                            ? s.startLog
                            : s.run,
                        icon: running ? LucideIcons.square : LucideIcons.play,
                        tone: running ? Tone.danger : Tone.filled,
                        onPressed: running ? _terminal.stop : _run,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!_expanded) ...[
          const SizedBox(width: 16),
          SizedBox(
            width: narrow ? 216 : 275,
            child: Panel(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Heading(s.favorites, icon: LucideIcons.star),
                  const SizedBox(height: 12),
                  const Divider(),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final item in deck.preferences.favorites)
                          Row(
                            children: [
                              Expanded(
                                child: TextButton(
                                  onPressed: running
                                      ? null
                                      : () {
                                          if (_logs) {
                                            setState(() => _mode = CommandMode.shell);
                                          }

                                          _setCommand(item);
                                        },
                                  style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                                  child: Text(
                                    item,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontFamily: 'JetBrains Mono',
                                      color: c.text,
                                    ),
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              IconAction(
                                LucideIcons.x,
                                s.remove,
                                () {
                                  deck.preferences.favorites.remove(item);
                                  deck.saveSettings();
                                },
                                extent: 24,
                                size: 14,
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const Divider(),
                  const SizedBox(height: 14),
                  Note(_logs ? s.logTip : s.consoleTip),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
