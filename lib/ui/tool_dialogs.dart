import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import '../core/adb.dart';
import '../core/commands.dart';
import '../core/models.dart';
import 'app_actions.dart';
import 'kit.dart';

Future<void> displayOptions(BuildContext context) async {
  final deck = context.deck;
  final phone = deck.phone;
  final s = context.s;

  if (phone == null) {
    toast(context, s.noDevice);

    return;
  }

  final original = deck.info.resolution.split('x');
  var width = original.first;
  var height = original.last;
  var density = deck.info.density;
  var invalid = false;

  final reset = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        Widget field(String label, String value, ValueChanged<String> changed) {
          return Expanded(
            child: TextFormField(
              initialValue: value,
              onChanged: changed,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(5),
              ],
              decoration: InputDecoration(labelText: label),
            ),
          );
        }

        return Sheet(
          title: s.display,
          icon: LucideIcons.scan,
          actions: [
            DeckButton(
              s.reset,
              icon: LucideIcons.rotateCcw,
              onPressed: () => Navigator.pop(context, true),
            ),
            DeckButton(
              s.apply,
              tone: Tone.filled,
              onPressed: () {
                final w = int.tryParse(width) ?? 0;
                final h = int.tryParse(height) ?? 0;
                final dpi = int.tryParse(density) ?? 0;

                if (w < 100 || h < 100 || dpi < 72 || dpi > 2000) {
                  update(() => invalid = true);

                  return;
                }

                Navigator.pop(context, false);
              },
            ),
          ],
          child: Column(
            children: [
              Note(s.displayWarning, warning: true),
              const SizedBox(height: 22),
              Row(
                children: [
                  field(s.width, width, (value) => width = value),
                  const SizedBox(width: 10),
                  field(s.height, height, (value) => height = value),
                  const SizedBox(width: 10),
                  field('DPI', density, (value) => density = value),
                ],
              ),
              if (invalid) ...[
                const SizedBox(height: 14),
                Text(s.invalidDisplay, style: TextStyle(color: context.colors.danger)),
              ],
            ],
          ),
        );
      },
    ),
  );

  if (reset == null || phone != deck.phone) {
    return;
  }

  await deck.perform(() async {
    try {
      await phone.display(
        reset: reset,
        resolution: reset ? null : '${width}x$height',
        density: reset ? null : int.parse(density),
      );
    } finally {
      await deck.updateInformation();
    }
  });
}

Future<void> statusIcons(BuildContext context) async {
  final deck = context.deck;
  final phone = deck.phone;
  final s = context.s;

  if (phone == null) {
    toast(context, s.noDevice);

    return;
  }

  final icons = await deck.perform(phone.hiddenIcons);

  if (icons == null || !context.mounted) {
    return;
  }

  final options = {
    'clock': s.clock,
    'battery': s.battery,
    'wifi': 'Wi-Fi',
    'bluetooth': 'Bluetooth',
    'mobile': s.mobile,
    'alarm_clock': s.alarm,
  };

  final reset = await showDialog<bool>(
    context: context,
    builder: (context) => Sheet(
      title: s.statusIcons,
      icon: LucideIcons.panelTop,
      actions: [
        DeckButton(s.reset, onPressed: () => Navigator.pop(context, true)),
        DeckButton(s.apply, tone: Tone.filled, onPressed: () => Navigator.pop(context, false)),
      ],
      child: StatefulBuilder(
        builder: (context, update) => Column(
          children: [
            Note(s.hideIcons),
            const SizedBox(height: 12),
            for (final option in options.entries)
              ToggleLine(option.value, icons.contains(option.key), (enabled) {
                update(() {
                  if (enabled) {
                    icons.add(option.key);
                  } else {
                    icons.remove(option.key);
                  }
                });
              }),
          ],
        ),
      ),
    ),
  );

  if (reset != null && phone == deck.phone) {
    await deck.perform(() => phone.changeIcons(reset ? null : icons));
  }
}

Future<void> rebootDevice(BuildContext context) async {
  final deck = context.deck;
  final phone = deck.phone;
  final s = context.s;
  var mode = '';

  if (phone == null) {
    toast(context, s.noDevice);

    return;
  }

  final modes = {
    '': s.normalReboot,
    'recovery': s.recovery,
    'bootloader': s.bootloader,
    'fastboot': 'Fastbootd',
  };

  final accepted = await confirm(
    context,
    title: s.reboot,
    icon: LucideIcons.power,
    action: s.reboot,
    danger: true,
    body: StatefulBuilder(
      builder: (context, update) => Column(
        children: [
          Heading(phone.device.title, icon: LucideIcons.smartphone),
          const SizedBox(height: 16),
          Choice<String>(
            value: mode,
            values: modes.keys.toList(),
            name: (value) => modes[value]!,
            onChanged: (value) => update(() => mode = value),
          ),
          const SizedBox(height: 16),
          Note(s.rebootHint, warning: true),
        ],
      ),
    ),
  );

  if (accepted && phone == deck.phone) {
    await deck.perform(() => phone.reboot(mode));
  }
}

String captureName(String ext) {
  final time = DateTime.now().toIso8601String().split('.').first.replaceAll(':', '-');

  return 'Open-ADB-Manager-$time.$ext';
}

Future<void> recordVideo(BuildContext context) async {
  final deck = context.deck;
  final phone = deck.phone;
  final s = context.s;
  var seconds = 30;

  if (phone == null) {
    toast(context, s.noDevice);

    return;
  }

  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final valid = seconds >= 1 && seconds <= 180;

        return Sheet(
          title: s.record,
          icon: LucideIcons.video,
          actions: [
            DeckButton(s.cancel, onPressed: () => Navigator.pop(context)),
            DeckButton(
              s.record,
              tone: Tone.filled,
              onPressed: valid ? () => Navigator.pop(context, true) : null,
            ),
          ],
          child: Column(
            children: [
              Note(s.recordHint),
              const SizedBox(height: 22),
              TextFormField(
                initialValue: '30',
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: s.recordTime,
                  errorText: valid ? null : s.invalidTime,
                ),
                onChanged: (value) => update(() => seconds = int.tryParse(value) ?? 0),
              ),
            ],
          ),
        );
      },
    ),
  );

  if (accepted != true || !context.mounted) {
    return;
  }

  try {
    final path = await getSaveLocation(
      suggestedName: captureName('mp4'),
      acceptedTypeGroups: [
        const XTypeGroup(label: 'MP4', extensions: ['mp4']),
      ],
    );

    if (path == null || phone != deck.phone) {
      return;
    }

    final saved = await deck.perform(() async {
      final started = DateTime.now();
      final timer = Timer.periodic(const Duration(seconds: 1), (_) {
        final elapsed = DateTime.now().difference(started).inSeconds;

        deck.operationItem = '${s.recording} $elapsed / $seconds s';
        deck.change();
      });

      try {
        deck.operationItem = s.recording;
        deck.change();
        await phone.record(path.path, seconds);

        return true;
      } finally {
        timer.cancel();
      }
    });

    if (saved == true && context.mounted) {
      toast(context, path.path);
    }
  } catch (e) {
    deck.fail(e);
  }
}

Future<void> launchMirror(BuildContext context) async {
  final deck = context.deck;
  final phone = deck.phone;
  final s = context.s;

  if (phone == null) {
    toast(context, s.noDevice);

    return;
  }

  final path = resolveTool('scrcpy', deck.preferences.scrcpy);

  if (path == null) {
    final open = await confirm(
      context,
      title: 'scrcpy',
      body: Note(s.scrcpyHint),
      action: s.settings,
    );

    if (open) {
      deck.navigate(Workspace.settings);
    }

    return;
  }

  try {
    final result = await Process.run(
      path,
      ['--serial', phone.device.serial],
      environment: {'ADB': deck.adbPath!},
    );

    if (result.exitCode != 0) {
      deck.fail('${result.stderr}');
    }
  } catch (e) {
    deck.fail(e);
  }
}

class ProcessDialog extends StatefulWidget {
  const ProcessDialog({required this.phone, super.key});

  final Phone phone;

  @override
  State<ProcessDialog> createState() => _ProcessDialogState();
}

class _ProcessDialogState extends State<ProcessDialog> {
  List<ProcessEntry>? _processes;
  String _query = '';
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_refresh());
      }
    });
  }

  Future<void> _refresh() async {
    final deck = context.deck;
    final phone = deck.phone;

    if (_loading || phone == null || phone != widget.phone) {
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final entries = await phone.processes();

      if (mounted && phone == deck.phone) {
        setState(() => _processes = entries);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final s = context.s;
    final c = context.colors;
    final changed = widget.phone != deck.phone;
    final apps = {for (final app in deck.apps) app.id: app};
    final list = (_processes ?? const <ProcessEntry>[]).where((entry) {
      return '${entry.name} ${entry.pid} ${entry.user}'.toLowerCase().contains(_query);
    }).toList();

    return Sheet(
      title: '${s.processes} · ${list.length}',
      width: 720,
      icon: LucideIcons.activity,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: s.search,
                    prefixIcon: const Icon(LucideIcons.search),
                  ),
                  onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
                ),
              ),
              const SizedBox(width: 12),
              IconAction(LucideIcons.refreshCw, s.refresh, _loading || changed ? null : _refresh),
            ],
          ),
          const SizedBox(height: 16),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null) Note(_error!, warning: true),
          if (changed)
            Note(s.changedDevice, warning: true)
          else
            SizedBox(
              height: MediaQuery.sizeOf(context).height * .45,
              child: ListView.builder(
                primary: false,
                itemCount: list.length,
                itemExtent: 47,
                itemBuilder: (context, index) {
                  final item = list[index];
                  final owner = 'u${widget.phone.user}_';
                  final app = item.user.startsWith(owner) ? apps[item.name.split(':').first] : null;

                  return Row(
                    children: [
                      SizedBox(
                        width: 60,
                        child: Text(item.pid, style: TextStyle(color: c.muted)),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Tooltip(
                              message: item.name,
                              child: Text(item.name, overflow: TextOverflow.ellipsis),
                            ),
                            Text(item.user, style: TextStyle(fontSize: 11, color: c.muted)),
                          ],
                        ),
                      ),
                      Text(formatBytes(item.memory), style: TextStyle(color: c.soft)),
                      const SizedBox(width: 14),
                      IconAction(
                        LucideIcons.circleStop,
                        s.stopApp,
                        app == null || deck.busy
                            ? null
                            : () async {
                                await runAction(context, PackageAction.stop, [app]);

                                if (mounted) {
                                  await _refresh();
                                }
                              },
                      ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
