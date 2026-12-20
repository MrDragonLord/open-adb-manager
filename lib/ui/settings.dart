import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import '../core/commands.dart';
import '../core/preferences.dart';
import 'app_actions.dart';
import 'artwork.dart';
import 'kit.dart';

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final prefs = deck.preferences;
    final s = context.s;
    final c = context.colors;

    final appearance = Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(s.appearance, icon: LucideIcons.palette),
          const SizedBox(height: 18),
          Text(s.language, style: TextStyle(color: c.soft)),
          const SizedBox(height: 7),
          Choice<String>(
            value: prefs.language,
            values: languages.keys.toList(),
            name: (key) => languages[key]!,
            onChanged: (value) {
              prefs.language = value;
              deck.saveSettings();
            },
          ),
          const SizedBox(height: 16),
          Text(s.theme, style: TextStyle(color: c.soft)),
          const SizedBox(height: 7),
          Choice<Appearance>(
            values: Appearance.values,
            value: prefs.appearance,
            name: (value) => switch (value) {
              Appearance.dark => s.dark,
              Appearance.light => s.light,
              Appearance.system => s.systemTheme,
            },
            icon: (value) => switch (value) {
              Appearance.dark => LucideIcons.moon,
              Appearance.light => LucideIcons.sun,
              Appearance.system => LucideIcons.monitor,
            },
            onChanged: (value) {
              prefs.appearance = value;
              deck.saveSettings();
            },
          ),
          const SizedBox(height: 18),
          const Divider(),
          const SizedBox(height: 10),
          ToggleLine(s.compact, prefs.compact, (value) {
            prefs.compact = value;
            deck.saveSettings();
          }),
          ToggleLine(s.icons, prefs.icons, (value) {
            prefs.icons = value;
            deck.saveSettings();
          }),
          ToggleLine(s.confirmStops, prefs.confirmStops, (value) {
            prefs.confirmStops = value;
            deck.saveSettings();
          }),
        ],
      ),
    );

    final connection = Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(s.connection, icon: LucideIcons.unplug),
          const SizedBox(height: 10),
          ToggleLine(s.autoRefresh, prefs.poll, (value) {
            prefs.poll = value;
            deck.saveSettings();
          }, hint: s.pollTip),
          const Divider(),
          ToggleLine(s.remember, prefs.rememberAddresses, (value) {
            prefs.rememberAddresses = value;

            if (!value) {
              prefs.addresses.clear();
            }

            deck.saveSettings();
          }, hint: s.historyTip),
          if (prefs.addresses.isNotEmpty)
            DeckButton(
              s.clearHistory,
              icon: LucideIcons.trash2,
              onPressed: () {
                prefs.addresses.clear();
                deck.saveSettings();
              },
            ),
          const Divider(),
          ToggleLine(
            s.autoCatalog,
            prefs.catalog,
            (value) async {
              if (value) {
                if (deck.phone != null) {
                  await requestCatalog(context);

                  return;
                }

                final accepted = await confirm(
                  context,
                  title: s.catalog,
                  body: Note(s.catalogExplain),
                  action: s.enable,
                );

                if (!accepted) {
                  return;
                }
              }

              prefs.catalog = value;
              deck.saveSettings();
            },
            hint: s.catalogExplain,
          ),
        ],
      ),
    );

    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    appearance,
                    const SizedBox(height: 16),
                    Panel(child: Note(s.privacyText)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    connection,
                    const SizedBox(height: 16),
                    const _ExternalTools(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExternalTools extends StatefulWidget {
  const _ExternalTools();

  @override
  State<_ExternalTools> createState() => _ExternalToolsState();
}

class _ExternalToolsState extends State<_ExternalTools> {
  final _adb = TextEditingController();
  final _scrcpy = TextEditingController();
  final _detected = <String, String?>{};
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_initialized) {
      final settings = context.deck.preferences;
      _adb.text = settings.adb;
      _scrcpy.text = settings.scrcpy;
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _adb.dispose();
    _scrcpy.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final deck = context.deck;
    final adb = _adb.text.trim();
    final scrcpy = _scrcpy.text.trim();

    if ((adb.isNotEmpty && resolveTool('adb', adb) == null) ||
        (scrcpy.isNotEmpty && resolveTool('scrcpy', scrcpy) == null)) {
      deck.fail(context.s.invalidPath);

      return;
    }

    _detected.clear();
    await deck.updatePaths(adb, scrcpy);

    if (mounted) {
      toast(context, context.s.done);
    }
  }

  Widget _field(String name, TextEditingController input) {
    final s = context.s;
    final path = input.text.trim().isEmpty
        ? _detected.putIfAbsent(name, () => resolveTool(name))
        : resolveTool(name, input.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: input,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: name,
                  hintText: s.detect,
                  suffixIcon: input.text.isEmpty
                      ? null
                      : IconAction(
                          LucideIcons.x,
                          s.clear,
                          () => setState(input.clear),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconAction(
              LucideIcons.folderOpen,
              s.browse,
              () async {
                final executable = await openFile();

                if (mounted && executable != null) {
                  setState(() => input.text = executable.path);
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        SelectableText(
          path ?? s.notFound,
          style: TextStyle(fontSize: 11, color: context.colors.muted),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(s.paths, icon: LucideIcons.folderCog),
          const SizedBox(height: 14),
          Note(s.pathHint),
          const SizedBox(height: 20),
          _field('adb', _adb),
          const SizedBox(height: 20),
          _field('scrcpy', _scrcpy),
          const SizedBox(height: 16),
          DeckButton(
            s.applyPaths,
            icon: LucideIcons.save,
            tone: Tone.filled,
            onPressed: context.deck.busy ? null : _save,
          ),
        ],
      ),
    );
  }
}

class AboutView extends StatelessWidget {
  const AboutView({super.key});

  Future<void> _license(BuildContext context) async {
    final text = await rootBundle.loadString('LICENSE');

    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => Sheet(title: 'MIT License', width: 640, child: SelectableText(text)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final key = Platform.isMacOS ? '⌘' : 'Ctrl';

    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: Column(
            children: [
              Panel(
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    const BrandMark(size: 66),
                    const SizedBox(height: 12),
                    const Text(
                      '$brand  $appVersion',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24),
                    ),
                    const SizedBox(height: 8),
                    BadgeText(s.openSource),
                    const SizedBox(height: 18),
                    Text(
                      s.aboutText,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.soft, fontSize: 14),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        DeckButton(
                          'MIT License',
                          icon: LucideIcons.scale,
                          onPressed: () => unawaited(_license(context)),
                        ),
                        DeckButton(
                          s.licenses,
                          icon: LucideIcons.bookOpen,
                          onPressed: () => showLicensePage(
                            context: context,
                            applicationName: brand,
                            applicationVersion: appVersion,
                            applicationIcon: const BrandMark(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Panel(
                child: Column(
                  children: [
                    Heading(s.shortcuts, icon: LucideIcons.keyboard),
                    const SizedBox(height: 12),
                    for (final (label, shortcut) in [
                      (s.searchApps, '$key + F'),
                      (s.selectAll, '$key + A'),
                      (s.rangeSelect, 'Shift + Click'),
                      (s.refresh, 'F5'),
                      (s.clearSelection, 'Esc'),
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Expanded(child: Text(label)),
                            BadgeText(shortcut, color: c.soft),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Panel(child: Note(s.privacyText)),
            ],
          ),
        ),
      ),
    );
  }
}
