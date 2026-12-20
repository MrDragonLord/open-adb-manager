import 'dart:async';

import 'package:flutter/services.dart';

import '../core/models.dart';
import 'app_actions.dart';
import 'artwork.dart';
import 'connection.dart';
import 'kit.dart';
import 'transfers.dart';

class ApplicationsView extends StatelessWidget {
  const ApplicationsView({super.key});

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;

    return LayoutBuilder(
      builder: (context, bounds) {
        final narrow = bounds.maxWidth < 1040;
        final gap = narrow ? 12.0 : 18.0;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Panel(
                padding: EdgeInsets.zero,
                child: deck.available ? const _AppTable() : const Disconnected(),
              ),
            ),
            SizedBox(width: gap),
            SizedBox(
              width: narrow ? 258 : 296,
              child: deck.available ? const _Actions() : const ConnectionGuide(),
            ),
          ],
        );
      },
    );
  }
}

class _AppTable extends StatefulWidget {
  const _AppTable();

  @override
  State<_AppTable> createState() => _AppTableState();
}

class _AppTableState extends State<_AppTable> {
  final _scroll = ScrollController();
  Object? _lastQuery;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final selection = deck.selection;
    final query = selection.query;
    final visible = deck.visible;
    final current = (query.search, query.sort, query.ascending, query.filter, query.selectedOnly);
    final compact = deck.preferences.compact;

    if (_lastQuery != current && _scroll.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(0);
        }
      });
    }

    _lastQuery = current;

    return LayoutBuilder(
      builder: (context, size) {
        final layout = _Columns(size.maxWidth, deck.preferences.icons);
        final checked = visible.where((app) => selection.ids.contains(app.id)).length;

        return Column(
          children: [
            _Filters(count: visible.length),
            const Divider(),
            _TableHeader(
              layout: layout,
              checked: checked == 0
                  ? false
                  : checked == visible.length
                  ? true
                  : null,
              toggle: visible.isEmpty || deck.busy
                  ? null
                  : () {
                      selection.setAll(visible, checked != visible.length);
                      deck.change();
                    },
            ),
            const Divider(),
            Expanded(
              child: visible.isEmpty
                  ? const _EmptyTable()
                  : ListView.builder(
                      controller: _scroll,
                      itemCount: visible.length,
                      itemExtent: compact ? 44 : 60,
                      itemBuilder: (context, index) {
                        final app = visible[index];

                        return _AppRow(
                          key: ValueKey(app.id),
                          app: app,
                          layout: layout,
                          selected: selection.ids.contains(app.id),
                          toggle: () {
                            selection.check(
                              app.id,
                              visible,
                              range: HardwareKeyboard.instance.isShiftPressed,
                            );

                            deck.change();
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final selection = deck.selection;
    final query = selection.query;
    final c = context.colors;
    final s = context.s;
    final narrow = MediaQuery.sizeOf(context).width < 1150;

    return SizedBox(
      height: 62,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (query.selectedOnly)
                      DeckButton(
                        s.showAll,
                        icon: LucideIcons.arrowLeft,
                        tone: Tone.accent,
                        onPressed: () {
                          query.selectedOnly = false;
                          deck.change();
                        },
                        height: 33,
                      )
                    else
                      for (final value in PackageFilter.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: DeckButton(
                            s.filter(value),
                            key: ValueKey(value),
                            tone: query.filter == value ? Tone.accent : Tone.transparent,
                            onPressed: () {
                              selection.filter(value);
                              deck.change();
                            },
                            padding: narrow ? 8 : 12,
                            height: 33,
                          ),
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            BadgeText('$count', color: c.soft),
          ],
        ),
      ),
    );
  }
}

class _Columns {
  const _Columns(this.width, this.icons);

  final double width;
  final bool icons;

  bool get version => width >= 735;

  bool get separatePackage => width >= 610;

  double get sizeWidth => width >= 655 ? 94 : 80;

  double get versionWidth => width >= 900 ? 116 : 96;

  Widget row({
    required Widget checkbox,
    required Widget name,
    required Widget package,
    required Widget versionText,
    required Widget size,
    required Widget more,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 9, right: 12),
      child: Row(
        children: [
          SizedBox(width: 37, child: Center(child: checkbox)),
          const SizedBox(width: 5),
          Expanded(flex: 10, child: name),
          if (separatePackage) Expanded(flex: 11, child: package),
          if (version) SizedBox(width: versionWidth, child: versionText),
          SizedBox(width: sizeWidth, child: size),
          const SizedBox(width: 12),
          SizedBox(width: 30, child: more),
        ],
      ),
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader({required this.layout, required this.checked, required this.toggle});

  final _Columns layout;
  final bool? checked;
  final VoidCallback? toggle;

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final query = deck.selection.query;
    final c = context.colors;
    final s = context.s;

    Widget label(SortField field) {
      final current = query.sort == field;

      return InkWell(
        onTap: () {
          query.orderBy(field);
          deck.change();
        },
        child: Row(
          mainAxisAlignment: field == SortField.size
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                s.column(field),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: current ? c.text : c.soft,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (current) ...[
              const SizedBox(width: 5),
              Icon(
                query.ascending ? LucideIcons.arrowUp : LucideIcons.arrowDown,
                color: c.accent,
                size: 13,
              ),
            ],
          ],
        ),
      );
    }

    return ColoredBox(
      color: c.layer.withValues(alpha: .66),
      child: SizedBox(
        height: 42,
        child: layout.row(
          checkbox: Tooltip(
            message: s.selectAll,
            child: Checkbox(
              key: const ValueKey('select-all'),
              value: checked,
              tristate: true,
              onChanged: toggle == null ? null : (_) => toggle!(),
            ),
          ),
          name: label(SortField.name),
          package: label(SortField.package),
          versionText: label(SortField.version),
          size: label(SortField.size),
          more: Choice<SortField>(
            values: SortField.values,
            name: s.column,
            value: query.sort,
            onChanged: (value) {
              query.orderBy(value);
              deck.change();
            },
            child: Icon(LucideIcons.arrowDownUp, size: 15, color: c.muted),
          ),
        ),
      ),
    );
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({
    required this.app,
    required this.layout,
    required this.selected,
    required this.toggle,
    super.key,
  });

  final AppEntry app;
  final _Columns layout;
  final bool selected;
  final VoidCallback toggle;

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final c = context.colors;
    final s = context.s;
    final compact = deck.preferences.compact;
    final muted = app.disabled || !app.installed;
    final package = Text(
      app.id,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: c.muted, fontSize: layout.separatePackage ? 12.5 : 11),
    );

    Widget data(String value, {bool right = false}) {
      return Text(
        value,
        maxLines: 1,
        textAlign: right ? TextAlign.right : TextAlign.left,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12.5,
          color: muted ? c.muted : c.soft,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    }

    return Material(
      color: selected ? c.selected : c.panel,
      child: InkWell(
        onTap: deck.busy ? null : toggle,
        onSecondaryTapDown: deck.busy
            ? null
            : (details) {
                unawaited(showAppMenu(context, app, details.globalPosition));
              },
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: c.divider),
              left: BorderSide(color: selected ? c.accent : Colors.transparent, width: 2),
            ),
          ),
          child: layout.row(
            checkbox: Checkbox(
              value: selected,
              semanticLabel: app.name,
              onChanged: deck.busy ? null : (_) => toggle(),
            ),
            name: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: deck.busy ? null : () => unawaited(showAppInfo(context, app)),
              child: Row(
                children: [
                  if (layout.icons) ...[
                    PackageIcon(app, size: compact ? 28 : 36),
                    SizedBox(width: compact ? 9 : 12),
                  ],
                  Expanded(
                    child: Tooltip(
                      message: '${app.name}\n${app.id}',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  app.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w500,
                                    fontSize: compact ? 13 : 14,
                                    color: muted ? c.muted : c.text,
                                  ),
                                ),
                              ),
                              if (muted) ...[
                                const SizedBox(width: 7),
                                Tooltip(
                                  message: app.disabled ? s.inactive : s.notInstalled,
                                  child: Icon(
                                    app.disabled ? LucideIcons.circlePause : LucideIcons.trash2,
                                    color: app.disabled ? c.warning : c.danger,
                                    size: 14,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (!layout.separatePackage) package,
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
              ),
            ),
            package: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Tooltip(message: app.id, child: package),
            ),
            versionText: Padding(
              padding: const EdgeInsets.only(right: 9),
              child: Tooltip(
                message: app.version,
                child: data(app.version.isEmpty ? '—' : app.version),
              ),
            ),
            size: data(formatBytes(app.bytes), right: true),
            more: Builder(
              builder: (context) => IconAction(
                LucideIcons.ellipsis,
                s.more,
                deck.busy
                    ? null
                    : () {
                        final box = context.findRenderObject()! as RenderBox;
                        unawaited(
                          showAppMenu(context, app, box.localToGlobal(const Offset(0, 30))),
                        );
                      },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyTable extends StatelessWidget {
  const _EmptyTable();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.s;
    final deck = context.deck;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.searchX, size: 34, color: c.muted),
          const SizedBox(height: 12),
          Text(deck.busy ? s.loading : s.noResults, style: Theme.of(context).textTheme.titleMedium),
          if (!deck.busy) ...[
            const SizedBox(height: 6),
            Text(s.noResultsTip, style: TextStyle(color: c.soft)),
            const SizedBox(height: 12),
            DeckButton(
              s.reset,
              onPressed: () {
                deck.selection.filter(PackageFilter.all);
                deck.selection.query.search = '';
                deck.change();
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions();

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final s = context.s;
    final c = context.colors;
    final info = deck.info;

    return LayoutBuilder(
      builder: (context, constraints) {
        final short = constraints.maxHeight < 650;
        final compact = constraints.maxHeight < 575;
        final tiny = constraints.maxHeight < 410;
        final gap = tiny
            ? 7.0
            : short
            ? 10.0
            : 14.0;

        Widget action(IconData icon, String name, VoidCallback run) {
          return DeckButton(
            name,
            icon: icon,
            onPressed: deck.busy ? null : run,
            tone: Tone.transparent,
            height: tiny
                ? 29
                : short
                ? 32
                : 39,
            leading: true,
            padding: 8,
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    Panel(
                      padding: EdgeInsets.symmetric(
                        horizontal: short ? 12 : 16,
                        vertical: tiny ? 8 : (short ? 12 : 16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DeckButton(
                            s.install,
                            icon: LucideIcons.packagePlus,
                            tone: Tone.filled,
                            height: tiny ? 35 : (short ? 39 : 44),
                            onPressed: deck.busy ? null : () => unawaited(showTransfer(context)),
                          ),
                          SizedBox(height: tiny ? 5 : 8),
                          action(
                            LucideIcons.upload,
                            s.upload,
                            () => unawaited(showTransfer(context, upload: true)),
                          ),
                          action(
                            LucideIcons.images,
                            deck.loadingIcons
                                ? s.loadingIcons
                                : deck.hasIcons
                                ? s.refreshIcons
                                : s.catalog,
                            () => unawaited(requestCatalog(context)),
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: tiny ? 4 : 6),
                            child: const Divider(),
                          ),
                          action(
                            LucideIcons.folderOpen,
                            s.loadPreset,
                            () => unawaited(loadPreset(context)),
                          ),
                          action(
                            LucideIcons.save,
                            s.savePreset,
                            () => unawaited(savePreset(context)),
                          ),
                          action(
                            LucideIcons.shieldCheck,
                            s.permissions,
                            () => unawaited(showPermissions(context)),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: gap),
                    SizedBox(
                      width: double.infinity,
                      child: DeckButton(
                        s.debloat,
                        icon: LucideIcons.sparkles,
                        tone: Tone.accent,
                        height: short ? 38 : 44,
                        onPressed: deck.busy ? null : () => unawaited(showDebloat(context)),
                      ),
                    ),
                    if (constraints.maxHeight >= 515) ...[
                      SizedBox(height: gap),
                      Panel(
                        padding: EdgeInsets.all(short ? 13 : 17),
                        child: Column(
                          children: [
                            ResourceMeter('RAM', info.memoryUsed, info.memoryTotal, c.accent),
                            SizedBox(height: short ? 12 : 17),
                            ResourceMeter(s.storage, info.diskUsed, info.diskTotal, c.blue),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SizedBox(height: gap),
            _SelectionPanel(compact: compact),
          ],
        );
      },
    );
  }
}

class ResourceMeter extends StatelessWidget {
  const ResourceMeter(this.name, this.used, this.total, this.color, {super.key});

  final String name;
  final int used;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12),
              ),
            ),
            Text(
              '${formatBytes(used, compact: true)} / ${formatBytes(total, compact: true)}',
              style: TextStyle(fontSize: 11.5, color: c.soft),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: total > 0 ? (used / total).clamp(0, 1) : 0,
          minHeight: 5,
          backgroundColor: c.hover,
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    );
  }
}

class _SelectionPanel extends StatefulWidget {
  const _SelectionPanel({required this.compact});

  final bool compact;

  @override
  State<_SelectionPanel> createState() => _SelectionPanelState();
}

class _SelectionPanelState extends State<_SelectionPanel> {
  PackageAction? _action;

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final c = context.colors;
    final s = context.s;
    final selection = deck.selection;
    final targets = deck.selected;
    final actions = PackageAction.values.where((action) {
      if (action == PackageAction.details || action == PackageAction.launch) {
        return targets.length == 1 && action.appliesTo(targets.single);
      }

      return targets.any(action.appliesTo);
    }).toList();

    final selected = actions.contains(_action) ? _action : null;
    final empty = targets.isEmpty;

    Future<void> apply() async {
      if (selected == null) {
        return;
      }

      await runAction(context, selected, targets);

      if (mounted) {
        setState(() => _action = null);
      }
    }

    final enabled = !deck.busy && selected != null;

    final chooser = Choice<PackageAction>(
      key: const ValueKey('batch-actions'),
      values: actions,
      value: selected,
      enabled: !deck.busy,
      name: s.action,
      icon: actionIcon,
      placeholder: s.chooseAction,
      onChanged: (value) => setState(() => _action = value),
    );

    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(s.selected, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(width: 8),
              BadgeText('${targets.length}', color: empty ? c.soft : c.accent),
              const Spacer(),
              IconAction(
                selection.query.selectedOnly ? LucideIcons.eyeOff : LucideIcons.eye,
                selection.query.selectedOnly ? s.showAll : s.showSelected,
                empty
                    ? null
                    : () {
                        selection.query
                          ..selectedOnly = !selection.query.selectedOnly
                          ..search = '';

                        deck.change();
                      },
                extent: 30,
                size: 16,
              ),
              IconAction(
                LucideIcons.x,
                s.clearSelection,
                empty
                    ? null
                    : () {
                        selection.clear();
                        deck.change();
                      },
                extent: 30,
                size: 16,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (widget.compact)
            Row(
              children: [
                Expanded(child: chooser),
                const SizedBox(width: 8),
                IconAction(
                  LucideIcons.circleCheck,
                  s.apply,
                  enabled ? apply : null,
                  key: const ValueKey('apply-batch'),
                  size: 23,
                  color: selected?.destructive ?? false ? c.danger : c.accent,
                ),
              ],
            )
          else ...[
            chooser,
            const SizedBox(height: 10),
            DeckButton(
              s.apply,
              key: const ValueKey('apply-batch'),
              icon: LucideIcons.check,
              tone: selected?.destructive ?? false ? Tone.danger : Tone.filled,
              onPressed: enabled ? apply : null,
            ),
          ],
        ],
      ),
    );
  }
}
