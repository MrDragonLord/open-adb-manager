import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';

import '../core/install_list.dart';
import '../core/models.dart';
import '../core/packages.dart';
import '../core/preferences.dart';
import 'applications.dart';
import 'artwork.dart';
import 'connection.dart';
import 'console.dart';
import 'kit.dart';
import 'settings.dart';
import 'tools.dart';
import 'transfers.dart';

class WorkspaceView extends StatefulWidget {
  const WorkspaceView({super.key});

  @override
  State<WorkspaceView> createState() => _WorkspaceViewState();
}

class _WorkspaceViewState extends State<WorkspaceView> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  final _workspaceFocus = FocusNode();
  bool _dragging = false;

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    _workspaceFocus.dispose();
    super.dispose();
  }

  void _edit(String text) {
    final deck = context.deck;
    deck.selection.query.search = text;
    deck.change();
  }

  void _focusSearch() {
    final deck = context.deck;

    if (deck.workspace == Workspace.apps) {
      _focus.requestFocus();
      _search.selection = TextSelection(baseOffset: 0, extentOffset: _search.text.length);
    }
  }

  void _escape() {
    final deck = context.deck;

    if (deck.workspace != Workspace.apps) {
      return;
    }

    if (_search.text.isNotEmpty) {
      _edit('');
    } else {
      deck.selection.clear();
      deck.change();
    }

    _workspaceFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final query = deck.selection.query;
    final c = context.colors;
    final s = context.s;
    final isMac = Platform.isMacOS;
    final searchEnabled = deck.workspace == Workspace.apps;

    if (_search.text != query.search) {
      _search.value = TextEditingValue(
        text: query.search,
        selection: TextSelection.collapsed(offset: query.search.length),
      );
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f5): () => unawaited(deck.refresh()),
        if (searchEnabled) ...{
          SingleActivator(LogicalKeyboardKey.keyF, control: !isMac, meta: isMac): _focusSearch,
          SingleActivator(LogicalKeyboardKey.keyA, control: !isMac, meta: isMac): () {
            if (!_focus.hasFocus) {
              deck.selection.setAll(deck.visible, true);
              deck.change();
            }
          },
          const SingleActivator(LogicalKeyboardKey.escape): _escape,
        },
      },
      child: Focus(
        autofocus: true,
        focusNode: _workspaceFocus,
        child: Scaffold(
          body: DropTarget(
            enable: deck.available && !deck.busy,
            onDragEntered: (_) => setState(() => _dragging = true),
            onDragExited: (_) => setState(() => _dragging = false),
            onDragDone: (event) {
              setState(() => _dragging = false);

              final paths = event.files.map((file) => file.path).toSet().toList();

              if (paths.length == 1 && isInstallList(paths.single)) {
                unawaited(showTransfer(context, files: paths));
              } else if (paths.isNotEmpty && paths.every(isInstaller)) {
                unawaited(showTransfer(context, files: paths));
              } else if (paths.isNotEmpty) {
                unawaited(showTransfer(context, upload: true, files: paths));
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                Column(
                  children: [
                    ColoredBox(
                      color: c.bar,
                      child: Column(
                        children: [
                          const _TopBar(),
                          _Navigation(
                            search: _search,
                            focus: _focus,
                            onEdit: _edit,
                          ),
                        ],
                      ),
                    ),
                    if (deck.busy)
                      LinearProgressIndicator(
                        minHeight: 2,
                        backgroundColor: c.border,
                        value: deck.operationTotal == 0
                            ? null
                            : (deck.operationIndex - 1) / deck.operationTotal,
                      )
                    else
                      Divider(height: 2, color: c.border),
                    if (deck.error != null || deck.catalogError != null || deck.iconsMissing)
                      _Failure(
                        text: deck.error ?? deck.catalogError ?? context.s.iconsMissing,
                      ),
                    if (deck.operationTotal > 0) const _Progress(),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                        child: IndexedStack(
                          index: deck.workspace.index,
                          sizing: StackFit.expand,
                          children: const [
                            ApplicationsView(),
                            ToolsView(),
                            ConsoleView(),
                            SettingsView(),
                            AboutView(),
                          ],
                        ),
                      ),
                    ),
                    const _StatusBar(),
                  ],
                ),
                if (_dragging)
                  ColoredBox(
                    color: c.canvas.withValues(alpha: .93),
                    child: Center(
                      child: Panel(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.fileUp, size: 38, color: c.accent),
                            const SizedBox(height: 14),
                            Text('${s.dropFiles}\n${s.upload}', textAlign: TextAlign.center),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final device = deck.device;
    final c = context.colors;
    final s = context.s;
    final preferences = deck.preferences;
    final dark = c.dark;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 1050;

    return SizedBox(
      height: 72,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Row(
          children: [
            const BrandMark(),
            const SizedBox(width: 10),
            Text.rich(
              TextSpan(
                text: 'Open ',
                children: [
                  TextSpan(
                    text: 'ADB',
                    style: TextStyle(color: c.accent),
                  ),
                  const TextSpan(text: ' Manager'),
                ],
              ),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: compact ? 17 : 21,
                letterSpacing: -.7,
                color: c.text,
              ),
            ),
            const SizedBox(width: 22),
            SizedBox(height: 30, child: VerticalDivider(width: 1, color: c.border)),
            const SizedBox(width: 18),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Choice<Device>(
                      enabled: !deck.busy && deck.devices.isNotEmpty,
                      values: deck.devices,
                      value: device,
                      name: (value) => '${value.title}  ·  ${value.serial}',
                      onChanged: (value) => unawaited(deck.refresh(serial: value.serial)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            device?.wifi ?? false ? LucideIcons.wifi : LucideIcons.smartphone,
                            color: deck.available ? c.accent : c.soft,
                            size: 21,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  device?.title ?? s.noDevice,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c.text,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  deck.available && deck.info.release.isNotEmpty
                                      ? 'Android ${deck.info.release}  ·  ${device!.serial}'
                                      : device == null
                                      ? s.waiting
                                      : s.deviceStatus(device),
                                  style: TextStyle(fontSize: 11.5, color: c.muted),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (deck.devices.isNotEmpty) ...[
                            const SizedBox(width: 12),
                            Icon(LucideIcons.chevronDown, size: 15, color: c.muted),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (deck.available && !compact)
                    BadgeText(
                      s.connected,
                      color: c.accent,
                      dot: true,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (device?.wifi ?? false)
              IconAction(
                LucideIcons.unplug,
                s.disconnect,
                deck.busy ? null : () => unawaited(deck.wireless(device!.serial, disconnect: true)),
              ),
            DeckButton(
              compact ? 'Wi-Fi' : s.wifi,
              onPressed: deck.busy ? null : () => unawaited(showWifi(context)),
              height: 36,
              icon: LucideIcons.wifi,
            ),
            const SizedBox(width: 10),
            IconAction(
              LucideIcons.refreshCw,
              '${s.refresh} (F5)',
              deck.busy ? null : deck.refresh,
            ),
            IconAction(
              dark ? LucideIcons.sun : LucideIcons.moon,
              dark ? s.light : s.dark,
              () {
                preferences.appearance = dark ? Appearance.light : Appearance.dark;
                deck.saveSettings();
              },
            ),
            const SizedBox(width: 4),
            Choice<String>(
              key: const ValueKey('language'),
              values: languages.keys.toList(),
              name: (value) => languages[value]!,
              value: preferences.language,
              onChanged: (value) {
                preferences.language = value;
                deck.saveSettings();
              },
              child: Padding(
                padding: const EdgeInsets.all(7),
                child: Row(
                  children: [
                    Icon(LucideIcons.languages, size: 17, color: c.soft),
                    const SizedBox(width: 6),
                    Text(
                      preferences.language.toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                    ),
                    const SizedBox(width: 4),
                    Icon(LucideIcons.chevronDown, size: 13, color: c.muted),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Navigation extends StatelessWidget {
  const _Navigation({required this.search, required this.focus, required this.onEdit});

  final TextEditingController search;
  final FocusNode focus;
  final ValueChanged<String> onEdit;

  static const icons = [
    LucideIcons.layoutGrid,
    LucideIcons.wrench,
    LucideIcons.squareTerminal,
    LucideIcons.settings2,
    LucideIcons.circleHelp,
  ];

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final c = context.colors;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 1000;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: SizedBox(
        height: 54,
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final section in Workspace.values)
                      _Tab(
                        key: ValueKey(section),
                        icon: icons[section.index],
                        section: section,
                        compact: compact,
                      ),
                  ],
                ),
              ),
            ),
            if (deck.workspace == Workspace.apps) ...[
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: SizedBox(
                  width: math.min(324, width * .255),
                  height: 37,
                  child: TextField(
                    key: const ValueKey('app-search'),
                    focusNode: focus,
                    controller: search,
                    onChanged: onEdit,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: compact ? context.s.search : context.s.searchApps,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      prefixIcon: Icon(LucideIcons.search, size: 16, color: c.muted),
                      prefixIconConstraints: const BoxConstraints(minWidth: 39),
                      suffixIconConstraints: const BoxConstraints(minWidth: 32, maxHeight: 32),
                      suffixIcon: search.text.isNotEmpty
                          ? IconAction(LucideIcons.x, context.s.clear, () => onEdit(''), size: 14)
                          : compact
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Text(
                                Platform.isMacOS ? '⌘ F' : 'Ctrl F',
                                style: TextStyle(color: c.muted, fontSize: 11),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.icon, required this.section, required this.compact, super.key});

  final IconData icon;
  final Workspace section;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final c = context.colors;
    final selected = section == deck.workspace;
    final color = selected ? c.accent : c.soft;
    final name = context.s.section(section);

    return Semantics(
      selected: selected,
      button: true,
      child: Tooltip(
        message: name,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => deck.navigate(section),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              height: 54,
              padding: EdgeInsets.fromLTRB(compact ? 11 : 16, 0, compact ? 11 : 16, 5),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: selected ? color : Colors.transparent, width: 2.5),
                ),
              ),
              child: Row(
                children: [
                  Icon(icon, size: 17, color: color),
                  if (!compact || selected) ...[
                    const SizedBox(width: 8),
                    Text(
                      name,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: color),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar();

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final c = context.colors;
    final s = context.s;
    final info = deck.info;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: DefaultTextStyle(
        style: TextStyle(fontSize: 11.5, fontFamily: 'Inter', color: c.muted),
        child: Row(
          children: [
            Icon(Icons.circle, size: 7, color: deck.hasAdb ? c.accent : c.warning),
            const SizedBox(width: 8),
            Text(deck.hasAdb ? s.adbReady : s.adbMissing),
            if (deck.available) ...[
              const SizedBox(width: 16),
              Text('${s.androidUser} ${info.user}'),
              if (info.battery != null) ...[
                const SizedBox(width: 16),
                Icon(
                  info.charging ? LucideIcons.batteryCharging : LucideIcons.batteryMedium,
                  size: 16,
                  color: c.muted,
                ),
                const SizedBox(width: 5),
                Text('${info.battery}%'),
              ],
            ],
            const Spacer(),
            if (deck.busy) ...[
              Text(
                deck.operationTotal == 0 && deck.operationItem.isNotEmpty
                    ? deck.operationItem
                    : s.working,
              ),
              const SizedBox(width: 14),
            ],
            const Text('$brand  v$appVersion'),
          ],
        ),
      ),
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return ColoredBox(
      color: c.danger.withValues(alpha: .10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 5),
        child: Row(
          children: [
            Icon(LucideIcons.triangleAlert, size: 17, color: c.danger),
            const SizedBox(width: 12),
            Expanded(
              child: SelectableText(text, maxLines: 2, style: TextStyle(color: c.danger)),
            ),
            IconAction(LucideIcons.copy, context.s.copy, () => copy(context, text)),
            IconAction(LucideIcons.x, context.s.close, context.deck.dismissError),
          ],
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress();

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final s = context.s;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
      child: Row(
        children: [
          BadgeText('${deck.operationIndex} / ${deck.operationTotal}'),
          const SizedBox(width: 12),
          Expanded(child: Text(deck.operationItem, maxLines: 1, overflow: TextOverflow.ellipsis)),
          DeckButton(
            deck.cancelling ? s.cancelPending : s.cancelAfter,
            icon: LucideIcons.circleStop,
            tone: Tone.danger,
            height: 32,
            onPressed: deck.cancelling ? null : deck.cancelAfterItem,
          ),
        ],
      ),
    );
  }
}
