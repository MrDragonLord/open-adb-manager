import 'dart:async';

import 'package:flutter/services.dart';

import '../core/commands.dart';
import '../core/models.dart';
import 'artwork.dart';
import 'kit.dart';

Future<void> showWifi(BuildContext context) async {
  final deck = context.deck;

  if (!deck.hasAdb) {
    deck.navigate(Workspace.settings);

    return;
  }

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _WifiDialog(),
  );
}

class _WifiDialog extends StatefulWidget {
  const _WifiDialog();

  @override
  State<_WifiDialog> createState() => _WifiDialogState();
}

class _WifiDialogState extends State<_WifiDialog> {
  final _host = TextEditingController();
  final _port = TextEditingController(text: '5555');
  final _code = TextEditingController();
  final _portFocus = FocusNode();

  bool _pair = false;
  List<String> _nearby = [];
  String? _result;
  bool _success = false;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _code.dispose();
    _portFocus.dispose();
    super.dispose();
  }

  void _switch(bool pair) {
    setState(() {
      _pair = pair;
      _nearby = [];
      _result = null;
      _code.clear();
      _port.clear();
    });
  }

  void _fill(String value) {
    final address = splitEndpoint(value);

    if (address == null) {
      return;
    }

    _host.text = address.host;
    _port.text = address.port;
    _port.selection = TextSelection.collapsed(offset: address.port.length);
    _portFocus.requestFocus();
    _code.clear();
  }

  Future<void> _discover() async {
    final deck = context.deck;
    final s = context.s;
    final found = await deck.discoverWireless(pairing: _pair);

    if (!mounted) {
      return;
    }

    setState(() {
      _nearby = found ?? [];
      _success = false;
      _result = found == null
          ? deck.error ?? s.failed
          : found.isEmpty
          ? s.noWireless
          : null;
    });

    if (found == null) {
      deck.dismissError();
    }
  }

  Future<void> _submit() async {
    final deck = context.deck;
    final s = context.s;
    final code = _code.text.trim();

    if (deck.busy) {
      return;
    }

    try {
      final address = endpoint(_host.text, _port.text);

      if (_pair && code.length != 6) {
        throw const FormatException();
      }

      _code.clear();
      final response = await deck.wireless(address, code: _pair ? code : null);

      if (!mounted) {
        return;
      }

      if (response == null) {
        setState(() {
          _success = false;
          _result = deck.error ?? s.failed;
        });

        deck.dismissError();
      } else if (_pair) {
        _switch(false);
        _portFocus.requestFocus();

        setState(() {
          _success = true;
          _result = s.paired;
        });
      } else {
        Navigator.pop(context);
      }
    } on FormatException {
      setState(() {
        _success = false;
        _result = s.invalidEndpoint;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final s = context.s;
    final c = context.colors;
    final history = deck.preferences.addresses;

    Widget addresses(String title, List<String> values, IconData icon) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          Text(title, style: TextStyle(color: c.soft)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final address in values)
                DeckButton(
                  address,
                  height: 32,
                  icon: icon,
                  onPressed: deck.busy ? null : () => _fill(address),
                ),
            ],
          ),
        ],
      );
    }

    return Sheet(
      title: s.wifi,
      icon: LucideIcons.wifi,
      actions: [
        DeckButton(s.cancel, onPressed: () => Navigator.pop(context)),
        DeckButton(
          deck.busy
              ? s.working
              : _pair
              ? s.pair
              : s.connect,
          key: const ValueKey('wifi-submit'),
          tone: Tone.filled,
          onPressed: deck.busy ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final pair in [false, true]) ...[
                if (pair) const SizedBox(width: 8),
                Expanded(
                  child: DeckButton(
                    pair ? s.pair : s.connect,
                    icon: pair ? LucideIcons.link : LucideIcons.wifi,
                    tone: _pair == pair ? Tone.accent : Tone.normal,
                    onPressed: deck.busy ? null : () => _switch(pair),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          Text(_pair ? s.pairTip : s.connectTip, style: TextStyle(color: c.soft)),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('wifi-host'),
                  autofocus: true,
                  controller: _host,
                  enabled: !deck.busy,
                  onChanged: _fill,
                  decoration: InputDecoration(labelText: s.host, hintText: '192.168.1.25'),
                  onSubmitted: (_) => _portFocus.requestFocus(),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 110,
                child: TextField(
                  key: const ValueKey('wifi-port'),
                  controller: _port,
                  focusNode: _portFocus,
                  enabled: !deck.busy,
                  decoration: InputDecoration(labelText: s.port),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(5),
                  ],
                  onSubmitted: _pair ? null : (_) => unawaited(_submit()),
                ),
              ),
              const SizedBox(width: 8),
              IconAction(
                LucideIcons.radar,
                s.discover,
                deck.busy ? null : _discover,
                key: const ValueKey('wifi-discover'),
              ),
            ],
          ),
          if (_pair) ...[
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('wifi-code'),
              controller: _code,
              obscureText: true,
              enabled: !deck.busy,
              decoration: InputDecoration(labelText: s.pairCode),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              onSubmitted: (_) => unawaited(_submit()),
            ),
          ],
          if (_nearby.isNotEmpty) addresses(s.nearby, _nearby, LucideIcons.smartphone),
          if (!_pair && history.isNotEmpty)
            addresses(s.recentAddresses, history, LucideIcons.history),
          if (_result != null) ...[
            const SizedBox(height: 16),
            SelectableText(_result!, style: TextStyle(color: _success ? c.accent : c.danger)),
          ],
        ],
      ),
    );
  }
}

class ConnectionGuide extends StatelessWidget {
  const ConnectionGuide({super.key});

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final s = context.s;
    final c = context.colors;
    final missing = !deck.hasAdb;
    final unauthorized = deck.device?.state == 'unauthorized';

    final steps = [
      (s.stepDeveloper, s.developerTip),
      (s.stepUsb, s.debugTip),
      (s.stepConfirm, s.approveTip),
    ];

    return SingleChildScrollView(
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Heading(s.setupGuide, icon: LucideIcons.cable),
            const SizedBox(height: 22),
            for (final (index, step) in steps.indexed) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: c.tint,
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: c.accent),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 3),
                        Text(step.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 5),
                        Text(step.$2, style: TextStyle(fontSize: 12, color: c.soft, height: 1.55)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ],
            const Divider(),
            const SizedBox(height: 14),
            Note(
              missing
                  ? s.adbHint
                  : unauthorized
                  ? s.allowHint
                  : s.connectTip,
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: DeckButton(
                missing ? s.settings : s.wifi,
                icon: missing ? LucideIcons.settings : LucideIcons.wifi,
                onPressed: deck.busy ? null : () => unawaited(showWifi(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Disconnected extends StatelessWidget {
  const Disconnected({super.key});

  @override
  Widget build(BuildContext context) {
    final deck = context.deck;
    final s = context.s;
    final c = context.colors;
    final missing = !deck.hasAdb;
    final unauthorized = deck.device?.state == 'unauthorized';
    final error = deck.connectionError;

    final title = switch (true) {
      _ when missing => s.adbMissing,
      _ when unauthorized => s.unauthorized,
      _ when error != null => s.failed,
      _ when deck.busy => s.loading,
      _ => s.usbTitle,
    };

    return LayoutBuilder(
      builder: (context, bounds) {
        final small = bounds.maxHeight < 460;

        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: bounds.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 475),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CustomPaint(
                        size: small ? const Size(255, 135) : const Size(340, 180),
                        painter: ConnectionArt(c),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: c.text,
                          fontWeight: FontWeight.w600,
                          fontSize: small ? 20 : 24,
                          letterSpacing: -.55,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SelectableText(
                        error ??
                            (missing
                                ? s.adbHint
                                : unauthorized
                                ? s.allowHint
                                : s.usbHint),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.soft, fontSize: 14, height: 1.6),
                      ),
                      const SizedBox(height: 24),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          DeckButton(
                            missing ? s.settings : s.refresh,
                            icon: missing ? LucideIcons.settings : LucideIcons.refreshCw,
                            onPressed: deck.busy
                                ? null
                                : () {
                                    if (missing) {
                                      deck.navigate(Workspace.settings);
                                    } else {
                                      unawaited(deck.refresh());
                                    }
                                  },
                            tone: Tone.filled,
                            padding: 18,
                            height: 42,
                          ),
                          if (!missing)
                            DeckButton(
                              s.wifi,
                              icon: LucideIcons.wifi,
                              onPressed: deck.busy ? null : () => unawaited(showWifi(context)),
                              height: 42,
                              padding: 18,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
