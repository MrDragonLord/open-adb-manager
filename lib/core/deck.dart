import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'adb.dart';
import 'commands.dart';
import 'models.dart';
import 'packages.dart';
import 'preferences.dart';
import 'selection.dart';

class BatchReport {
  BatchReport(this.total);

  final int total;
  final successes = <String, String>{};
  final errors = <String, String>{};

  int get completed => successes.length + errors.length;

  bool get cancelled => completed < total;
}

class Deck extends ChangeNotifier {
  Deck(this.preferences, {this.store, Adb? client}) : _injected = client {
    _resolveAdb();
  }

  final Preferences preferences;
  final PreferenceStore? store;
  final Adb? _injected;
  final selection = AppSelection();

  Adb? _client;
  Timer? _timer;
  bool _disposed = false;
  bool _polling = false;
  int _revision = 0;
  bool _cancel = false;

  Workspace workspace = Workspace.apps;
  String? adbPath;
  String? error;
  String? catalogError;
  bool loadingIcons = false;
  bool iconsMissing = false;
  String? connectionError;
  List<Device> devices = [];
  Device? device;
  Phone? phone;
  DeviceInfo info = const DeviceInfo();
  List<AppEntry> apps = [];
  bool busy = false;
  int operationIndex = 0;
  int operationTotal = 0;
  String operationItem = '';

  bool get available => phone != null;

  bool get hasAdb => _client != null;

  bool get hasIcons => apps.any((app) => app.icon != null);

  bool get cancelling => _cancel;

  List<AppEntry> get visible => selection.query.apply(apps, selection.ids);

  List<AppEntry> get selected => apps.where((app) => selection.ids.contains(app.id)).toList();

  void _resolveAdb() {
    adbPath = resolveTool('adb', preferences.adb);
    final path = adbPath;

    _client = _injected ?? (path == null ? null : Adb(ProcessRunner(path)));
  }

  Future<void> start() async {
    await refresh();

    if (!_disposed) {
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 4), (_) => unawaited(_poll()));
    }
  }

  void change() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void navigate(Workspace next) {
    workspace = next;
    change();
  }

  void saveSettings() {
    change();

    final storage = store;

    if (storage != null) {
      unawaited(storage.save(preferences).catchError(fail));
    }
  }

  Future<void> updatePaths(String adb, String scrcpy) async {
    if (busy) {
      return;
    }

    final restart = preferences.adb != adb || adbPath != resolveTool('adb', adb);
    preferences.adb = adb;
    preferences.scrcpy = scrcpy;
    saveSettings();

    if (restart) {
      _resolveAdb();

      _clearDevice();
      await refresh();
    }
  }

  void fail(Object message) {
    error = message.toString();
    change();
  }

  void dismissError() {
    error = null;
    catalogError = null;
    iconsMissing = false;
    change();
  }

  Future<T?> perform<T>(Future<T> Function() task) async {
    if (busy || _disposed) {
      return null;
    }

    _revision++;
    busy = true;
    _cancel = false;
    error = null;
    change();

    try {
      return await task();
    } catch (e) {
      fail(e);

      return null;
    } finally {
      busy = false;
      operationIndex = 0;
      operationTotal = 0;
      operationItem = '';
      _cancel = false;
      change();
    }
  }

  Future<void> _poll() async {
    final client = _client;

    if (_disposed || busy || _polling || !preferences.poll || client == null) {
      return;
    }

    final revision = _revision;
    _polling = true;

    try {
      final current = await client.devices();

      if (revision != _revision || _disposed) {
        return;
      }

      if (!listEquals(devices, current) || connectionError != null) {
        await refresh(known: current);
      }
    } catch (e) {
      if (revision == _revision && !_disposed) {
        connectionError = e.toString();
        _clearDevice();
        change();
      }
    } finally {
      _polling = false;
    }
  }

  void _clearDevice() {
    device = null;
    phone = null;
    info = const DeviceInfo();
    apps = [];
    catalogError = null;
    iconsMissing = false;
    selection.reset();
  }

  Future<void> refresh({String? serial, List<Device>? known}) async {
    if (busy) {
      return;
    }

    final client = _client;

    if (client == null) {
      _clearDevice();
      devices = [];
      change();

      return;
    }

    await perform(() async {
      connectionError = null;

      try {
        devices = known ?? await client.devices();
        final requested = serial ?? device?.serial;
        final preferred = devices.where((d) => d.serial == requested).firstOrNull;
        final next = preferred ?? devices.where((d) => d.ready).firstOrNull ?? devices.firstOrNull;

        if (next != device) {
          _clearDevice();
        }

        device = next;
        change();

        if (next == null || !next.ready) {
          return;
        }

        final session = await client.attach(next);

        if (session.user != phone?.user) {
          apps = [];
          info = const DeviceInfo();
          catalogError = null;
          iconsMissing = false;
          selection.reset();
        }

        phone = session;
        await _reload(session, catalog: preferences.catalog);
      } catch (e) {
        connectionError = e.toString();
        phone = null;
        info = const DeviceInfo();
        catalogError = null;
        iconsMissing = false;
        apps = [];
        selection.reset();
      }
    });
  }

  Future<void> _reload(Phone session, {bool catalog = false}) async {
    final previous = {for (final app in apps) app.id: app};
    final result = await (session.apps(), session.information()).wait;
    var changed = false;

    apps = result.$1.map((app) {
      final old = previous[app.id];

      if (old == null || old.versionCode != app.versionCode || old.path != app.path) {
        changed = true;

        return app;
      }

      return app.update(details: old.details);
    }).toList();
    info = result.$2;
    selection.retain(apps);
    change();

    if (catalog && apps.isNotEmpty && (changed || !hasIcons)) {
      await _loadCatalog(session);
    }

    if (apps.any((app) => app.bytes == 0)) {
      try {
        apps = await session.withBaseSizes(apps);
      } on CommandError {
        // A missing stat utility does not prevent package management.
      }
    }
  }

  Future<void> _loadCatalog(Phone session) async {
    catalogError = null;
    iconsMissing = false;
    loadingIcons = true;
    change();

    try {
      final file = await rootBundle.load('assets/device/catalog.dex');
      final details = await session.readCatalog(Uint8List.sublistView(file));

      iconsMissing =
          apps.any((app) => app.installed) &&
          !apps.any((app) => app.installed && details[app.id]?.icon != null);

      apps = [
        for (final app in apps) app.update(details: details[app.id]?.withFallback(app.details)),
      ];
    } catch (e) {
      catalogError = e.toString();
    } finally {
      loadingIcons = false;
      change();
    }
  }

  Future<void> loadCatalog() async {
    final session = phone;

    if (session != null) {
      await perform(() => _loadCatalog(session));
    }
  }

  Future<void> updateInformation() async {
    final session = phone;

    if (session != null) {
      info = await session.information();
      change();
    }
  }

  Future<List<String>?> discoverWireless({required bool pairing}) async {
    final client = _client;

    if (client == null) {
      return null;
    }

    return perform(() => client.discover(pairing: pairing));
  }

  Future<String?> wireless(String address, {String? code, bool disconnect = false}) async {
    final client = _client;

    if (client == null) {
      return null;
    }

    final result = await perform(() => client.wifi(address, code: code, disconnect: disconnect));

    if (result != null && code == null) {
      if (preferences.rememberAddresses && !disconnect) {
        preferences.addresses
          ..remove(address)
          ..insert(0, address);

        saveSettings();
      }

      await refresh(serial: disconnect ? null : address);
    }

    return result;
  }

  void cancelAfterItem() {
    _cancel = true;
    change();
  }

  Future<BatchReport?> batch(
    Iterable<String> items,
    Future<String> Function(String) execute, {
    bool reload = false,
    bool catalog = false,
  }) {
    final session = phone;

    return perform(() async {
      final report = BatchReport(items.length);
      operationTotal = items.length;

      for (final item in items) {
        if (_cancel || _disposed) {
          break;
        }

        operationIndex++;
        operationItem = item;
        change();

        try {
          report.successes[item] = await execute(item);
        } catch (e) {
          report.errors[item] = e.toString();
        }
      }

      if (reload && session != null && !_disposed) {
        try {
          await _reload(session, catalog: catalog && preferences.catalog);
        } catch (e) {
          fail(e);
        }
      }

      return report;
    });
  }

  Future<BatchReport?> apply(
    PackageAction action,
    List<AppEntry> targets, {
    bool keepData = false,
    String? folder,
  }) async {
    final session = phone;
    final byId = {for (final app in targets.where(action.appliesTo)) app.id: app};

    if (session == null) {
      return null;
    }

    final report = await batch(
      byId.keys,
      (id) async {
        if (action == PackageAction.export) {
          return session.exportPackage(byId[id]!, folder!);
        }

        return session.act(action, id, keepData: keepData);
      },
      reload: const {
        PackageAction.disable,
        PackageAction.enable,
        PackageAction.uninstall,
        PackageAction.restore,
      }.contains(action),
    );

    if (report != null && action != PackageAction.details && action != PackageAction.launch) {
      selection.ids.removeAll(report.successes.keys);
      selection.retain(apps);
      change();
    }

    return report;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();

    final runner = _client?.runner;

    if (runner is ProcessRunner) {
      runner.cancel();
    }

    super.dispose();
  }
}
