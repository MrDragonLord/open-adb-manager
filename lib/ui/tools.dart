import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

import 'applications.dart';
import 'artwork.dart';
import 'connection.dart';
import 'kit.dart';
import 'tool_dialogs.dart';

class ToolsView extends StatelessWidget {
  const ToolsView({super.key});

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;

    if (!deck.available) {
      return const Panel(padding: EdgeInsets.zero, child: Disconnected());
    }

    return LayoutBuilder(
      builder: (context, bounds) {
        final narrow = bounds.maxWidth < 1040;
        final gap = narrow ? 12.0 : 18.0;

        return Row(
          children: [
            SizedBox(
              width: narrow ? 215 : 270,
              child: const _DevicePanel(),
            ),
            SizedBox(width: gap),
            Expanded(child: _Screen(key: ValueKey((deck.device, deck.info.user)))),
            SizedBox(width: gap),
            SizedBox(
              width: narrow ? 230 : 280,
              child: const _ToolList(),
            ),
          ],
        );
      },
    );
  }
}

class _DevicePanel extends StatelessWidget {
  const _DevicePanel();

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final info = deck.info;
    final c = context.colors;
    final s = context.s;
    final entries = {
      s.manufacturer: info.brand,
      s.model: info.model,
      s.serial: deck.device?.serial ?? '',
      'Android': '${info.release} (API ${info.sdk})',
      'CPU / ABI': '${info.hardware} · ${info.abi}',
      s.build: info.build,
      s.resolution: '${info.resolution} · ${info.density} dpi',
    };

    return Panel(
      child: ListView(
        children: [
          Heading(s.deviceInfo, icon: LucideIcons.smartphone),
          const SizedBox(height: 18),
          for (final entry in entries.entries) ...[
            Text(entry.key, style: TextStyle(color: c.muted, fontSize: 11.5)),
            const SizedBox(height: 3),
            SelectableText(
              entry.value.isEmpty ? '—' : entry.value,
              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
            ),
            const SizedBox(height: 13),
          ],
          const Divider(),
          const SizedBox(height: 17),
          ResourceMeter('RAM', info.memoryUsed, info.memoryTotal, c.accent),
          const SizedBox(height: 16),
          ResourceMeter(s.storage, info.diskUsed, info.diskTotal, c.blue),
          if (info.battery != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  info.charging ? LucideIcons.batteryCharging : LucideIcons.batteryMedium,
                  color: c.accent,
                ),
                const SizedBox(width: 9),
                Expanded(child: Text(s.battery)),
                Text('${info.battery}%'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ToolList extends StatelessWidget {
  const _ToolList();

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final s = context.s;

    Future<void> processes() async {
      final phone = deck.phone;

      if (phone == null) {
        toast(context, s.noDevice);

        return;
      }

      await showDialog<void>(
        context: context,
        builder: (_) => ProcessDialog(phone: phone),
      );
    }

    Widget action(IconData icon, String label, Future<void> Function() run) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: DeckButton(
          label,
          icon: icon,
          leading: true,
          onPressed: deck.busy ? null : () => unawaited(run()),
        ),
      );
    }

    return ListView(
      children: [
        Panel(
          padding: const EdgeInsets.fromLTRB(14, 17, 14, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Heading(s.tools, icon: LucideIcons.wrench),
              const SizedBox(height: 16),
              action(LucideIcons.activity, s.processes, processes),
              action(LucideIcons.scan, s.display, () => displayOptions(context)),
              action(LucideIcons.panelTop, s.statusIcons, () => statusIcons(context)),
              action(LucideIcons.video, s.record, () => recordVideo(context)),
              action(LucideIcons.monitorSmartphone, s.mirror, () => launchMirror(context)),
              action(LucideIcons.power, s.reboot, () => rebootDevice(context)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          child: Column(
            children: [
              Heading(s.navigation, icon: LucideIcons.gamepad2),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _Key(LucideIcons.volume1, s.volumeDown, 'VOLUME_DOWN'),
                  _Key(LucideIcons.volume2, s.volumeUp, 'VOLUME_UP'),
                  _Key(LucideIcons.camera, s.camera, 'CAMERA'),
                  _Key(LucideIcons.power, s.power, 'POWER'),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(),
              const SizedBox(height: 10),
              const _NavigationKeys(),
            ],
          ),
        ),
      ],
    );
  }
}

class _NavigationKeys extends StatelessWidget {
  const _NavigationKeys();

  @override
  Widget build(BuildContext context) {
    final s = context.s;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _Key(LucideIcons.chevronLeft, s.back, 'BACK'),
        _Key(LucideIcons.circle, s.home, 'HOME'),
        _Key(LucideIcons.square, s.recent, 'APP_SWITCH'),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key(this.icon, this.label, this.code);

  final IconData icon;
  final String label;
  final String code;

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final phone = deck.phone;

    return IconAction(
      icon,
      label,
      deck.busy
          ? null
          : () {
              if (phone == null) {
                toast(context, context.s.noDevice);

                return;
              }

              unawaited(deck.perform(() => phone.key(code)));
            },
      extent: 40,
      size: 19,
    );
  }
}

class _Screen extends StatefulWidget {
  const _Screen({super.key});

  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> {
  Uint8List? _image;
  Offset? _start;
  int _width = 1080;
  int _height = 2320;

  Future<void> _capture() async {
    final deck = context.deck;
    final phone = deck.phone;

    if (phone == null) {
      toast(context, context.s.noDevice);

      return;
    }

    final bytes = await deck.perform(phone.screenshot);

    if (bytes != null && mounted && phone == deck.phone) {
      final header = ByteData.sublistView(bytes);

      setState(() {
        _image = bytes;
        _width = header.getUint32(16);
        _height = header.getUint32(20);
      });
    }
  }

  Future<void> _save() async {
    final bytes = _image;
    final deck = context.deck;

    if (bytes == null) {
      return;
    }

    try {
      final location = await getSaveLocation(
        suggestedName: captureName('png'),
        acceptedTypeGroups: [
          const XTypeGroup(label: 'PNG', extensions: ['png']),
        ],
      );

      if (location != null) {
        await File(location.path).writeAsBytes(bytes, flush: true);

        if (mounted) {
          toast(context, location.path);
        }
      }
    } catch (e) {
      deck.fail(e);
    }
  }

  Future<void> _touch(Offset end, Size view) async {
    final start = _start;
    final deck = context.deck;
    final phone = deck.phone;

    if (start == null || phone == null || deck.busy || _image == null) {
      return;
    }

    _start = null;

    List<String> point(Offset p) => [
      '${(p.dx * _width / view.width).round().clamp(0, _width - 1)}',
      '${(p.dy * _height / view.height).round().clamp(0, _height - 1)}',
    ];

    await deck.perform(() async {
      if ((start - end).distance < 5) {
        await phone.shell(['input', 'tap', ...point(end)]);
      } else {
        await phone.shell(['input', 'swipe', ...point(start), ...point(end), '360']);
      }

      await Future<void>.delayed(const Duration(milliseconds: 350));
    });

    if (mounted && phone == deck.phone) {
      await _capture();
    }
  }

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final c = context.colors;
    final s = context.s;
    final bytes = _image;

    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, bounds) {
                final scale = math.min(
                  (bounds.maxWidth - 16) / _width,
                  (bounds.maxHeight - 22) / _height,
                );
                final size = Size(_width * scale, _height * scale);

                return Center(
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xff080c13),
                      border: Border.all(color: c.muted.withValues(alpha: .42), width: 2),
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .12),
                          blurRadius: 16,
                          offset: const Offset(0, 7),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: SizedBox.fromSize(
                        size: size,
                        child: bytes == null
                            ? const _IdleScreen()
                            : MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: Listener(
                                  onPointerDown: (event) => _start = event.localPosition,
                                  onPointerCancel: (_) => _start = null,
                                  onPointerUp: (event) =>
                                      unawaited(_touch(event.localPosition, size)),
                                  child: Image.memory(bytes, gaplessPlayback: true),
                                ),
                              ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Text(
            bytes == null ? s.previewScreen : s.screenTap,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: c.muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              DeckButton(
                bytes == null ? s.screenshot : s.refresh,
                icon: bytes == null ? LucideIcons.camera : LucideIcons.refreshCw,
                tone: Tone.filled,
                onPressed: deck.busy ? null : _capture,
              ),
              DeckButton(
                s.saveImage,
                icon: LucideIcons.download,
                onPressed: bytes == null ? null : _save,
              ),
              if (bytes != null)
                IconAction(LucideIcons.x, s.clear, () => setState(() => _image = null)),
            ],
          ),
        ],
      ),
    );
  }
}

class _IdleScreen extends StatelessWidget {
  const _IdleScreen();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff213459), Color(0xff173338), Color(0xff0f1729)],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 10,
            child: CircleAvatar(radius: 4, backgroundColor: Color(0xff080f1c)),
          ),
          BrandMark(size: 58),
          Positioned(
            bottom: 11,
            child: SizedBox(
              width: 54,
              height: 3,
              child: ColoredBox(color: Color(0x99ffffff)),
            ),
          ),
        ],
      ),
    );
  }
}
