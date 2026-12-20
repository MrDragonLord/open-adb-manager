import 'dart:async';

import 'package:file_selector/file_selector.dart';

import '../core/models.dart';
import 'artwork.dart';
import 'kit.dart';
import 'transfers.dart';

Future<void> requestCatalog(BuildContext context) async {
  final deck = context.deck;
  final phone = deck.phone;
  final s = context.s;

  if (phone == null) {
    toast(context, s.noDevice);

    return;
  }

  if (deck.preferences.catalog) {
    await deck.loadCatalog();

    return;
  }

  var always = true;

  final accepted = await confirm(
    context,
    title: s.catalog,
    action: s.load,
    icon: LucideIcons.images,
    body: StatefulBuilder(
      builder: (context, update) => Column(
        children: [
          Note(s.catalogExplain),
          const SizedBox(height: 14),
          ToggleLine(s.autoCatalog, always, (v) => update(() => always = v)),
        ],
      ),
    ),
  );

  if (!accepted) {
    return;
  }

  if (phone != deck.phone) {
    deck.fail(s.changedDevice);

    return;
  }

  deck.preferences.catalog = always;
  deck.saveSettings();
  await deck.loadCatalog();
}

Future<void> runAction(
  BuildContext context,
  PackageAction action,
  List<AppEntry> requested,
) async {
  final deck = context.deck;
  final device = deck.device;
  final phone = deck.phone;
  final s = context.s;
  final apps = requested.where(action.appliesTo).toList();
  final skipped = requested.length - apps.length;

  if (apps.isEmpty || device == null) {
    toast(context, s.notApplicable);

    return;
  }

  final warning = switch (action) {
    PackageAction.disable => s.disableWarn,
    PackageAction.uninstall => s.deleteWarn,
    PackageAction.clear => s.clearWarn,
    PackageAction.stop => s.stopWarn,
    PackageAction.restore => s.restoreHint,
    PackageAction.export => s.apkOnly,
    _ => null,
  };

  final needsConfirmation = switch (action) {
    PackageAction.launch || PackageAction.details => false,
    PackageAction.stop => deck.preferences.confirmStops || apps.length > 1,
    _ => true,
  };

  var keep = false;
  String? folder;

  if (needsConfirmation) {
    final accepted = await confirm(
      context,
      title: '${s.action(action)} · ${apps.length}',
      icon: actionIcon(action),
      action: s.action(action),
      danger: action.destructive,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(device.title, icon: LucideIcons.smartphone),
          const SizedBox(height: 4),
          Text('${device.serial} · ${s.androidUser} ${deck.info.user}'),
          if (warning != null) ...[
            const SizedBox(height: 16),
            Note(warning, warning: action.destructive),
          ],
          const SizedBox(height: 16),
          Panel(
            padding: const EdgeInsets.all(12),
            color: context.colors.canvas,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 185),
              child: SingleChildScrollView(
                primary: false,
                child: SelectableText(
                  apps.map((app) => app.id).join('\n'),
                  style: TextStyle(color: context.colors.soft, height: 1.65, fontSize: 12.5),
                ),
              ),
            ),
          ),
          if (skipped > 0) ...[
            const SizedBox(height: 10),
            Text('${s.skipped} · $skipped'),
          ],
          if (action == PackageAction.uninstall)
            StatefulBuilder(
              builder: (context, update) => ToggleLine(
                s.keepData,
                keep,
                (value) => update(() => keep = value),
              ),
            ),
        ],
      ),
    );

    if (!accepted || !context.mounted) {
      return;
    }
  }

  if (action == PackageAction.export) {
    try {
      folder = await getDirectoryPath(confirmButtonText: s.save);
    } catch (e) {
      deck.fail(e);

      return;
    }

    if (folder == null) {
      return;
    }
  }

  if (device != deck.device || phone != deck.phone) {
    deck.fail(s.changedDevice);

    return;
  }

  final report = await deck.apply(action, apps, keepData: keep, folder: folder);

  if (context.mounted && report != null) {
    await reportResult(context, report);
  }
}

Future<void> showAppMenu(BuildContext context, AppEntry app, Offset position) async {
  final s = context.s;
  final deck = context.deck;
  final device = deck.device;
  final session = deck.phone;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final rect = Rect.fromLTWH(position.dx, position.dy, 1, 1);

  PopupMenuItem<Object> entry(Object value, IconData icon, String name, {bool danger = false}) {
    final c = context.colors;

    return PopupMenuItem(
      value: value,
      height: 36,
      child: Row(
        children: [
          Icon(icon, size: 16, color: danger ? c.danger : c.soft),
          const SizedBox(width: 11),
          Flexible(
            child: Text(name, style: TextStyle(color: danger ? c.danger : c.text)),
          ),
        ],
      ),
    );
  }

  final result = await showMenu<Object>(
    context: context,
    position: RelativeRect.fromRect(rect, Offset.zero & overlay.size),
    items: [
      entry('info', LucideIcons.info, s.info),
      entry('copy', LucideIcons.copy, s.copy),
      if (app.installed) entry('permissions', LucideIcons.shieldCheck, s.permissions),
      const PopupMenuDivider(),
      for (final action in [
        PackageAction.launch,
        PackageAction.details,
        PackageAction.export,
        PackageAction.restore,
        PackageAction.enable,
        PackageAction.disable,
        PackageAction.stop,
        PackageAction.clear,
        PackageAction.uninstall,
      ])
        if (action.appliesTo(app))
          entry(
            action,
            actionIcon(action),
            s.action(action),
            danger: action == PackageAction.uninstall || action == PackageAction.clear,
          ),
    ],
  );

  if (!context.mounted || result == null || device != deck.device || session != deck.phone) {
    return;
  }

  switch (result) {
    case 'info':
      await showAppInfo(context, app);
    case 'copy':
      await copy(context, app.id);
    case 'permissions':
      await showPermissions(context, app: app);
    case PackageAction():
      await runAction(context, result, [app]);
  }
}

Future<void> showAppInfo(BuildContext context, AppEntry app) async {
  final deck = context.deck;
  final device = deck.device;
  final session = deck.phone;
  final s = context.s;
  final state = !app.installed
      ? s.notInstalled
      : app.disabled
      ? s.inactive
      : s.active;

  final result = await showDialog<String>(
    context: context,
    builder: (context) => Sheet(
      title: s.info,
      width: 540,
      actions: [
        if (app.installed)
          DeckButton(
            s.permissions,
            icon: LucideIcons.shieldCheck,
            onPressed: () => Navigator.pop(context, 'permissions'),
          ),
        if (PackageAction.launch.appliesTo(app))
          DeckButton(
            s.launch,
            tone: Tone.filled,
            icon: LucideIcons.play,
            onPressed: () => Navigator.pop(context, 'launch'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PackageIcon(app, size: 52),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(app.name, style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    SelectableText(app.id, style: TextStyle(color: context.colors.soft)),
                  ],
                ),
              ),
              IconAction(LucideIcons.copy, s.copy, () => copy(context, app.id)),
            ],
          ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              BadgeText(app.system ? s.system : s.user, color: context.colors.blue),
              BadgeText(state, color: app.disabled ? context.colors.warning : null),
            ],
          ),
          const SizedBox(height: 14),
          for (final pair in {
            s.version: app.version,
            s.versionCode: app.versionCode,
            s.size: formatBytes(app.bytes),
            s.path: app.path,
          }.entries)
            if (pair.value.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 130,
                      child: Text(pair.key, style: TextStyle(color: context.colors.soft)),
                    ),
                    Expanded(child: SelectableText(pair.value)),
                  ],
                ),
              ),
        ],
      ),
    ),
  );

  if (!context.mounted || device != deck.device || session != deck.phone) {
    return;
  }

  if (result == 'launch') {
    await runAction(context, PackageAction.launch, [app]);
  } else if (result == 'permissions') {
    await showPermissions(context, app: app);
  }
}

Future<void> showPermissions(BuildContext context, {AppEntry? app}) async {
  final deck = context.deck;
  final phone = deck.phone;
  final s = context.s;

  if (phone == null) {
    toast(context, s.noDevice);

    return;
  }

  final targets = app == null ? deck.selected.where((a) => a.installed).toList() : [app];

  if (targets.isEmpty) {
    toast(context, s.selectedHint);

    return;
  }

  final permissions = <String, Map<String, bool>>{};

  final report = await deck.batch(targets.map((target) => target.id), (id) async {
    final entries = await phone.permissions(id);

    for (final entry in entries) {
      permissions.putIfAbsent(entry.name, () => {})[id] = entry.granted;
    }

    return '';
  });

  if (!context.mounted || report == null) {
    return;
  }

  if (report.errors.isNotEmpty || report.cancelled) {
    await reportResult(context, report);

    return;
  }

  if (permissions.isEmpty) {
    toast(context, s.noPermissions);

    return;
  }

  final edits = <String, bool>{};
  var filter = '';

  final accepted = await confirm(
    context,
    title: '${s.permissions} · ${targets.length}',
    icon: LucideIcons.shieldCheck,
    action: s.apply,
    body: StatefulBuilder(
      builder: (context, update) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Note(s.permissionHint),
          const SizedBox(height: 14),
          SelectableText(
            targets.map((target) => target.id).join(', '),
            style: TextStyle(fontSize: 12, color: context.colors.muted),
          ),
          const SizedBox(height: 16),
          TextField(
            onChanged: (value) => update(() => filter = value.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: s.findPermission,
              prefixIcon: const Icon(LucideIcons.search, size: 16),
              suffixText: edits.isEmpty ? null : '${s.selected} · ${edits.length}',
            ),
          ),
          const SizedBox(height: 8),
          if (!permissions.keys.any((name) => name.toLowerCase().contains(filter)))
            Note(s.noResults),
          for (final permission in permissions.entries.where(
            (entry) => entry.key.toLowerCase().contains(filter),
          )) ...[
            Builder(
              builder: (context) {
                final name = permission.key;
                final states = permission.value;
                final granted = states.values.where((value) => value).length;
                final mixed = granted > 0 && granted < states.length;
                final current = edits[name] ?? (mixed ? null : granted > 0);

                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  tristate: true,
                  title: Text(
                    name.replaceFirst('android.permission.', ''),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    edits.containsKey(name)
                        ? edits[name]!
                              ? s.grant
                              : s.revoke
                        : '$granted / ${states.length}',
                    style: TextStyle(color: context.colors.soft, fontSize: 12),
                  ),
                  value: current,
                  onChanged: (_) {
                    update(() {
                      if (mixed && current == false) {
                        edits.remove(name);
                      } else {
                        final enabled = current != true;

                        if (!mixed && (granted > 0) == enabled) {
                          edits.remove(name);
                        } else {
                          edits[name] = enabled;
                        }
                      }
                    });
                  },
                );
              },
            ),
            const Divider(),
          ],
        ],
      ),
    ),
  );

  if (!accepted || edits.isEmpty || !context.mounted) {
    return;
  }

  if (phone != deck.phone) {
    deck.fail(s.changedDevice);

    return;
  }

  final jobs = <String, (String, String, bool)>{};

  for (final edit in edits.entries) {
    for (final app in permissions[edit.key]!.entries) {
      if (app.value != edit.value) {
        jobs['${app.key} · ${edit.key}'] = (app.key, edit.key, edit.value);
      }
    }
  }

  final changes = await deck.batch(jobs.keys, (key) async {
    final (id, name, grant) = jobs[key]!;

    await phone.setPermission(id, name, grant);

    return '';
  });

  if (context.mounted && changes != null) {
    await reportResult(context, changes);
  }
}

Future<void> showDebloat(BuildContext context) async {
  final deck = context.deck;
  final session = deck.phone;
  final device = deck.device;
  final s = context.s;
  final selected = <String>{};

  // Exact IDs only. Avoid guessing from prefixes such as "com.android".
  final categories = {
    s.social: {
      'com.facebook.katana',
      'com.facebook.orca',
      'com.facebook.lite',
      'com.instagram.android',
      'com.zhiliaoapp.musically',
      'com.twitter.android',
      'com.snapchat.android',
      'com.linkedin.android',
    },
    s.media: {
      'com.netflix.mediaclient',
      'com.spotify.music',
      'com.google.android.apps.youtube.music',
      'com.google.android.youtube',
      'com.google.android.videos',
      'com.google.android.music',
      'com.amazon.avod.thirdpartyclient',
      'com.android.music',
    },
    s.office: {
      'com.microsoft.office.word',
      'com.microsoft.office.excel',
      'com.microsoft.office.powerpoint',
      'com.microsoft.office.officehubrow',
      'com.microsoft.skydrive',
      'com.google.android.apps.docs',
      'com.google.android.apps.docs.editors.sheets',
      'com.google.android.apps.docs.editors.slides',
      'com.google.android.apps.docs.editors.docs',
    },
    s.extras: {
      'com.google.android.apps.wellbeing',
      'com.google.android.projection.gearhead',
      'com.google.android.apps.tachyon',
      'com.android.printspooler',
      'com.samsung.android.game.gamehome',
      'com.samsung.android.app.tips',
      'com.miui.player',
      'com.miui.videoplayer',
      'com.xiaomi.midrop',
      'com.google.android.apps.books',
      'com.google.android.play.games',
    },
  };

  final groups = {
    for (final entry in categories.entries)
      entry.key: deck.apps.where((app) {
        return app.installed && app.system && !app.disabled && entry.value.contains(app.id);
      }).toList(),
  }..removeWhere((_, list) => list.isEmpty);

  if (groups.isEmpty) {
    toast(context, s.debloatEmpty);

    return;
  }

  final accepted = await confirm(
    context,
    title: s.debloat,
    action: s.review,
    icon: LucideIcons.sparkles,
    body: StatefulBuilder(
      builder: (context, update) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Note(s.debloatHint),
          for (final group in groups.entries) ...[
            const SizedBox(height: 20),
            Heading(group.key),
            const SizedBox(height: 8),
            for (final app in group.value)
              CheckboxListTile(
                value: selected.contains(app.id),
                contentPadding: EdgeInsets.zero,
                secondary: PackageIcon(app, size: 30),
                title: Text(app.name, style: const TextStyle(fontSize: 13)),
                subtitle: Text(app.id, style: const TextStyle(fontSize: 11.5)),
                onChanged: (value) => update(() {
                  if (value ?? false) {
                    selected.add(app.id);
                  } else {
                    selected.remove(app.id);
                  }
                }),
              ),
          ],
        ],
      ),
    ),
  );

  if (accepted && selected.isNotEmpty && device == deck.device && session == deck.phone) {
    deck.selection.loadPreset(selected, deck.apps);
    deck.change();
  }
}
