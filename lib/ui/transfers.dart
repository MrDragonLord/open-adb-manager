import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;

import '../core/deck.dart';
import '../core/install_list.dart';
import '../core/models.dart';
import '../core/packages.dart';
import 'kit.dart';

const _presetFile = XTypeGroup(label: 'TXT', extensions: ['txt', 'preset', 'lst']);
const _apkFile = XTypeGroup(label: 'APK, APKS, XAPK, APKM', extensions: installers);
const _listFile = XTypeGroup(label: 'APK list', extensions: ['apklist']);

Future<void> reportResult(BuildContext context, BatchReport report) async {
  final s = context.s;
  final summary = '${s.completed}  ${report.successes.length} / ${report.total}';

  if (report.errors.isEmpty && !report.cancelled) {
    toast(context, summary);

    return;
  }

  await showDialog<void>(
    context: context,
    builder: (context) => Sheet(
      title: report.cancelled ? s.cancelled : s.errors,
      width: 580,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BadgeText(summary),
          for (final item in report.errors.entries) ...[
            const SizedBox(height: 15),
            SelectableText(item.key, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 5),
            SelectableText(item.value, style: TextStyle(color: context.colors.danger)),
          ],
        ],
      ),
    ),
  );
}

Future<void> loadPreset(BuildContext context) async {
  final deck = context.deck;
  final device = deck.device;
  final session = deck.phone;
  final s = context.s;

  try {
    final file = await openFile(acceptedTypeGroups: [_presetFile]);

    if (file == null || !context.mounted) {
      return;
    }

    final ids = readPreset(await file.readAsString());

    if (!context.mounted) {
      return;
    }

    if (device != deck.device || session != deck.phone) {
      deck.fail(s.changedDevice);

      return;
    }

    if (ids.isEmpty) {
      deck.fail(s.invalidPreset);

      return;
    }

    final missing = deck.selection.loadPreset(ids, deck.apps);
    deck.change();

    if (missing.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (_) => Sheet(
          title: '${s.presetMissing} (${missing.length})',
          child: SelectableText(missing.join('\n')),
        ),
      );
    }
  } catch (e) {
    deck.fail(e);
  }
}

Future<void> savePreset(BuildContext context) async {
  final deck = context.deck;
  final ids = deck.selection.ids.isEmpty
      ? deck.visible.map((app) => app.id).toSet()
      : deck.selection.ids.toSet();

  if (ids.isEmpty) {
    toast(context, context.s.noResults);

    return;
  }

  try {
    final location = await getSaveLocation(
      suggestedName: 'open-adb-manager-${ids.length}.txt',
      acceptedTypeGroups: [_presetFile],
    );

    if (location == null) {
      return;
    }

    await File(location.path).writeAsString(writePreset(ids), flush: true);

    if (context.mounted) {
      toast(context, '${context.s.done} · ${ids.length} · ${location.path}');
    }
  } catch (e) {
    deck.fail(e);
  }
}

Future<List<String>> _chooseFiles(bool upload) async {
  final files = await openFiles(acceptedTypeGroups: upload ? [] : [_apkFile]);

  return files.map((item) => item.path).toList();
}

Future<List<String>?> _readList(BuildContext context, String path) async {
  final s = context.s;

  try {
    final list = await InstallList.read(File(path));

    if (list.missing.isEmpty) {
      return list.files;
    }

    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => Sheet(
          title: s.missingInstallers,
          child: SelectableText(list.missing.join('\n')),
        ),
      );
    }
  } on FormatException {
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => Sheet(title: s.loadInstallList, child: Text(s.invalidInstallList)),
      );
    }
  }

  return null;
}

class _TransferOptions {
  _TransferOptions(this.files);

  final List<String> files;
  bool split = false;
  bool grant = false;
  bool downgrade = false;
  String destination = '/sdcard/Download';

  void addFiles(List<String> paths) {
    final known = files.toSet();
    files.addAll(paths.where(known.add));

    split = false;
    grant = false;
    downgrade = false;
  }
}

Future<void> showTransfer(
  BuildContext context, {
  bool upload = false,
  List<String>? files,
}) async {
  final deck = context.deck;
  final phone = deck.phone;
  final s = context.s;

  if (phone == null) {
    toast(context, s.noDevice);

    return;
  }

  try {
    final selected = files ?? (upload ? await _chooseFiles(true) : <String>[]);

    if ((upload && selected.isEmpty) || !context.mounted) {
      return;
    }

    final fromList = !upload && selected.length == 1 && isInstallList(selected.single);
    final paths = fromList ? await _readList(context, selected.single) : selected;

    if (paths == null || !context.mounted) {
      return;
    }

    final queue = paths.where((file) => File(file).existsSync()).toSet().toList();

    if (queue.length != paths.toSet().length || (!upload && !queue.every(isInstaller))) {
      deck.fail(s.notFound);

      return;
    }

    final options = _TransferOptions(queue);
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => _TransferDialog(
        options: options,
        upload: upload,
        target: phone.device,
      ),
    );

    if (answer != true || !context.mounted) {
      return;
    }

    if (phone != deck.phone) {
      deck.fail(s.changedDevice);

      return;
    }

    final report = await deck.batch(
      options.split ? [p.basename(queue.first)] : queue,
      (path) {
        if (upload) {
          return phone.upload(path, options.destination.trim());
        }

        if (options.split) {
          return phone.install(queue, grant: options.grant, downgrade: options.downgrade);
        }

        return phone.installFile(path, grant: options.grant, downgrade: options.downgrade);
      },
      reload: !upload,
      catalog: true,
    );

    if (context.mounted && report != null) {
      await reportResult(context, report);
    }
  } catch (e) {
    deck.fail(e);
  }
}

class _TransferDialog extends StatefulWidget {
  const _TransferDialog({
    required this.options,
    required this.upload,
    required this.target,
  });

  final _TransferOptions options;
  final bool upload;
  final Device target;

  @override
  State<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<_TransferDialog> {
  late final _folder = TextEditingController(text: widget.options.destination);

  @override
  void dispose() {
    _folder.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    try {
      final extra = await _chooseFiles(widget.upload);

      if (extra.isEmpty || !mounted) {
        return;
      }

      setState(() => widget.options.addFiles(extra));
    } catch (e) {
      if (mounted) {
        toast(context, e.toString());
      }
    }
  }

  Future<void> _loadList() async {
    try {
      final selection = await openFile(acceptedTypeGroups: [_listFile]);

      if (selection == null || !mounted) {
        return;
      }

      final files = await _readList(context, selection.path);

      if (files != null && mounted) {
        setState(() => widget.options.addFiles(files));
      }
    } catch (e) {
      if (mounted) {
        toast(context, e.toString());
      }
    }
  }

  Future<void> _saveList() async {
    final s = context.s;
    final files = widget.options.files.toList();

    try {
      final place = await getSaveLocation(
        suggestedName: 'install.apklist',
        initialDirectory: p.dirname(files.first),
        acceptedTypeGroups: [_listFile],
      );

      if (place == null) {
        return;
      }

      await InstallList.save(File(place.path), files);

      if (mounted) {
        toast(context, '${s.done} · ${place.path}');
      }
    } on FormatException {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (_) => Sheet(title: s.saveInstallList, child: Text(s.installListLocation)),
        );
      }
    } catch (e) {
      if (mounted) {
        toast(context, e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.options;
    final files = options.files;
    final c = context.colors;
    final s = context.s;
    final upload = widget.upload;
    final valid = files.isNotEmpty && (!upload || options.destination.trim().startsWith('/'));

    return Sheet(
      title: upload ? s.upload : s.installFiles,
      width: 580,
      icon: upload ? LucideIcons.upload : LucideIcons.packagePlus,
      actions: [
        DeckButton(s.cancel, onPressed: () => Navigator.pop(context)),
        DeckButton(
          '${upload ? s.send : s.install} (${files.length})',
          tone: Tone.filled,
          onPressed: valid ? () => Navigator.pop(context, true) : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(
            widget.target.title,
            icon: LucideIcons.smartphone,
            trailing: DeckButton(s.addFiles, height: 33, icon: LucideIcons.plus, onPressed: _add),
          ),
          const SizedBox(height: 14),
          if (!upload) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                DeckButton(
                  s.loadInstallList,
                  icon: LucideIcons.folderOpen,
                  onPressed: _loadList,
                ),
                DeckButton(
                  s.saveInstallList,
                  icon: LucideIcons.save,
                  onPressed: files.isEmpty ? null : _saveList,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (files.isEmpty) Note(s.installListHelp),
          ],
          if (files.isNotEmpty)
            Panel(
              padding: EdgeInsets.zero,
              color: c.canvas,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ListView.builder(
                  shrinkWrap: true,
                  primary: false,
                  itemCount: files.length,
                  itemExtent: 42,
                  itemBuilder: (context, index) {
                    final path = files[index];

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          Icon(upload ? LucideIcons.file : LucideIcons.package, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Tooltip(
                              message: path,
                              child: Text(p.basename(path), overflow: TextOverflow.ellipsis),
                            ),
                          ),
                          IconAction(
                            LucideIcons.x,
                            s.remove,
                            () {
                              setState(() {
                                files.removeAt(index);
                                options.split = false;
                              });
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          const SizedBox(height: 16),
          if (upload) ...[
            TextField(
              controller: _folder,
              onChanged: (value) => setState(() => options.destination = value),
              decoration: InputDecoration(labelText: s.destination),
            ),
            const SizedBox(height: 16),
          ] else if (files.isNotEmpty) ...[
            if (files.length > 1 && files.every((path) => path.toLowerCase().endsWith('.apk')))
              ToggleLine(s.splitApk, options.split, (v) => setState(() => options.split = v)),
            ToggleLine(s.grantAll, options.grant, (v) => setState(() => options.grant = v)),
            ToggleLine(
              s.downgrade,
              options.downgrade,
              (v) => setState(() => options.downgrade = v),
            ),
            const SizedBox(height: 8),
          ],
          if (files.isNotEmpty) Note(upload ? s.uploadWarn : s.installTip, warning: true),
        ],
      ),
    );
  }
}
