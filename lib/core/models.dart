import 'dart:convert';
import 'dart:typed_data';

enum Workspace { apps, tools, console, settings, about }

enum PackageFilter { all, system, user, disabled, removed }

enum SortField { name, package, version, size }

enum PackageAction {
  disable,
  enable,
  uninstall,
  restore,
  export,
  stop,
  clear,
  launch,
  details;

  bool get destructive => switch (this) {
    disable || uninstall || clear || stop => true,
    _ => false,
  };

  bool appliesTo(AppEntry app) => switch (this) {
    disable => app.installed && !app.disabled,
    enable => app.installed && app.disabled,
    restore => !app.installed,
    launch || stop => app.installed && !app.disabled,
    export => app.installed || app.system,
    _ => app.installed,
  };
}

class Device {
  const Device(this.serial, this.state, {this.model = '', this.transport = ''});

  final String serial;
  final String state;
  final String model;
  final String transport;

  bool get ready => state == 'device';

  bool get wifi => serial.contains(':') || serial.contains('._adb-tls-connect.');

  String get title => model.isEmpty ? serial : model;

  static List<Device> parse(String text) {
    final devices = <Device>[];

    for (final line in const LineSplitter().convert(text)) {
      final fields = line.trim().split(RegExp(r'\s+'));

      if (fields.length < 2 ||
          fields.first.startsWith('*') ||
          fields.first == 'List' ||
          fields.first.startsWith('adb:')) {
        continue;
      }

      final attributes = <String, String>{};

      for (final extra in fields.skip(2)) {
        final split = extra.indexOf(':');

        if (split > 0) {
          attributes[extra.substring(0, split)] = extra.substring(split + 1);
        }
      }

      devices.add(
        Device(
          fields.first,
          fields[1] == 'no' ? 'no permissions' : fields[1],
          model: attributes['model']?.replaceAll('_', ' ') ?? '',
          transport: attributes['transport_id'] ?? '',
        ),
      );
    }

    return devices;
  }

  @override
  bool operator ==(Object other) =>
      other is Device &&
      serial == other.serial &&
      state == other.state &&
      model == other.model &&
      transport == other.transport;

  @override
  int get hashCode => Object.hash(serial, state, model, transport);
}

class DeviceInfo {
  const DeviceInfo({
    this.user = 0,
    this.brand = '',
    this.model = '',
    this.release = '',
    this.sdk = '',
    this.abi = '',
    this.build = '',
    this.hardware = '',
    this.resolution = '',
    this.density = '',
    this.memoryTotal = 0,
    this.memoryUsed = 0,
    this.diskTotal = 0,
    this.diskUsed = 0,
    this.battery,
    this.charging = false,
  });

  final int user;
  final String brand;
  final String model;
  final String release;
  final String sdk;
  final String abi;
  final String build;
  final String hardware;
  final String resolution;
  final String density;
  final int memoryTotal;
  final int memoryUsed;
  final int diskTotal;
  final int diskUsed;
  final int? battery;
  final bool charging;

  static DeviceInfo parse(String text, int user) {
    String value(String pattern) =>
        RegExp(pattern, multiLine: true).firstMatch(text)?.group(1)?.trim() ?? '';

    String prop(String key) => value(r'^\[' + RegExp.escape(key) + r'\]: \[(.*?)\]');

    String display(String field) {
      final matches = RegExp('(?:Physical|Override) $field: (\\S+)').allMatches(text);

      return matches.isEmpty ? '' : matches.last.group(1)!;
    }

    int number(String key) => int.tryParse(value('^$key:\\s+(\\d+)')) ?? 0;

    final total = number('MemTotal');
    final available = number('MemAvailable');
    final disk = RegExp(
      r'^\S+\s+(\d+)\s+(\d+)\s+\d+\s+\d+%\s+/\S*',
      multiLine: true,
    ).firstMatch(text);
    final level = int.tryParse(value(r'^\s*level:\s*(\d+)'));
    final scale = int.tryParse(value(r'^\s*scale:\s*(\d+)')) ?? 100;

    return DeviceInfo(
      user: user,
      brand: prop('ro.product.manufacturer'),
      model: prop('ro.product.model'),
      release: prop('ro.build.version.release'),
      sdk: prop('ro.build.version.sdk'),
      abi: prop('ro.product.cpu.abi'),
      build: prop('ro.build.display.id'),
      hardware: prop('ro.hardware'),
      resolution: display('size'),
      density: display('density'),
      memoryTotal: total * 1024,
      memoryUsed: (total - available).clamp(0, total) * 1024,
      diskTotal: (int.tryParse(disk?[1] ?? '') ?? 0) * 1024,
      diskUsed: (int.tryParse(disk?[2] ?? '') ?? 0) * 1024,
      battery: level == null || scale <= 0 ? null : (level * 100 / scale).round().clamp(0, 100),
      charging: RegExp(r'^\s*(?:USB|AC|Wireless) powered: true', multiLine: true).hasMatch(text),
    );
  }
}

bool validPackage(String id) =>
    RegExp(r'^[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z0-9_]+)*$').hasMatch(id) && id.length <= 255;

String fallbackName(String id, [String path = '']) {
  final file = path.split('/').last.replaceFirst(RegExp(r'\.apk$'), '');
  final label = file.isEmpty || file == 'base' ? id.split('.').last : file;
  final words = label
      .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .split(RegExp('[ _-]'))
      .where((part) => part.isNotEmpty);

  return words.isEmpty ? id : words.map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');
}

class AppDetails {
  const AppDetails({this.name = '', this.version = '', this.bytes = 0, this.icon});

  final String name;
  final String version;
  final int bytes;
  final Uint8List? icon;

  AppDetails withFallback(AppDetails previous) => AppDetails(
    name: name.isEmpty ? previous.name : name,
    version: version.isEmpty ? previous.version : version,
    bytes: bytes > 0 ? bytes : previous.bytes,
    icon: icon ?? previous.icon,
  );

  static Uint8List? _readIcon(Object? encoded) {
    if (encoded is! String || encoded.isEmpty) {
      return null;
    }

    try {
      final bytes = base64Decode(encoded);

      // Check the PNG header before counting the image as loaded.
      if (bytes.length < 33) {
        return null;
      }

      final header = ByteData.sublistView(bytes);

      if (header.getUint32(0) != 0x89504e47 || header.getUint32(4) != 0x0d0a1a0a) {
        return null;
      }

      return bytes;
    } on FormatException {
      return null;
    }
  }

  static Map<String, AppDetails> parse(String data) {
    final details = <String, AppDetails>{};

    for (final line in const LineSplitter().convert(data)) {
      if (!line.startsWith('{') || line.length > 256 * 1024) {
        continue;
      }

      try {
        final Object? row = jsonDecode(line);

        if (row is! Map<String, Object?>) {
          continue;
        }

        final id = row['id'];
        final icon = row['icon'];

        if (id is! String || !validPackage(id)) {
          continue;
        }

        final name =
            row['label']
                ?.toString()
                .replaceAll(RegExp(r'[\u0000-\u001f\u202a-\u202e\u2066-\u2069]'), ' ')
                .trim() ??
            '';
        details[id] = AppDetails(
          name: name,
          version: row['version']?.toString() ?? '',
          bytes: int.tryParse(row['bytes'].toString()) ?? 0,
          icon: _readIcon(icon),
        );
      } on FormatException {
        // A malformed row should not discard the rest of the catalog.
      }
    }

    return details;
  }
}

class AppEntry {
  const AppEntry(
    this.id, {
    this.system = false,
    this.installed = true,
    this.disabled = false,
    this.versionCode = '',
    this.details = const AppDetails(),
    this.path = '',
  });

  final String id;
  final String versionCode;
  final String path;
  final bool system;
  final bool installed;
  final bool disabled;
  final AppDetails details;

  String get name => details.name.isEmpty ? fallbackName(id, path) : details.name;

  String get version => details.version.isEmpty ? versionCode : details.version;

  int get bytes => details.bytes;

  Uint8List? get icon => details.icon;

  AppEntry update({bool? disabled, bool? installed, AppDetails? details}) => AppEntry(
    id,
    system: system,
    installed: installed ?? this.installed,
    disabled: disabled ?? this.disabled,
    versionCode: versionCode,
    path: path,
    details: details ?? this.details,
  );

  bool matches(PackageFilter filter) => switch (filter) {
    PackageFilter.all => installed,
    PackageFilter.system => installed && system,
    PackageFilter.user => installed && !system,
    PackageFilter.disabled => installed && disabled,
    PackageFilter.removed => !installed,
  };

  static final _package = RegExp(
    r'^package:(?:(/.*)=)?([A-Za-z][\w.]*)(?:\s+versionCode:(\d+))?$',
  );

  static List<AppEntry> parse({
    required String packages,
    required String installed,
    required String system,
    required String disabled,
    Map<String, AppDetails> details = const {},
  }) {
    Iterable<RegExpMatch> rows(String data) => const LineSplitter()
        .convert(data)
        .map((line) => _package.firstMatch(line.trim()))
        .whereType<RegExpMatch>()
        .where((m) => validPackage(m[2]!));

    Set<String> ids(String data) => rows(data).map((m) => m[2]!).toSet();

    final live = ids(installed);
    final vendor = ids(system);
    final stopped = ids(disabled);
    final result = <String, AppEntry>{};

    for (final m in rows(packages)) {
      final id = m[2]!;
      result[id] = AppEntry(
        id,
        system: vendor.contains(id),
        installed: live.contains(id),
        disabled: live.contains(id) && stopped.contains(id),
        versionCode: m[3] ?? '',
        path: m[1] ?? '',
        details: details[id] ?? const AppDetails(),
      );
    }

    return result.values.toList();
  }
}

class AppQuery {
  AppQuery({
    this.filter = PackageFilter.all,
    this.sort = SortField.name,
    this.ascending = true,
    this.selectedOnly = false,
    this.search = '',
  });

  PackageFilter filter;
  SortField sort;
  bool ascending;
  bool selectedOnly;
  String search;

  void orderBy(SortField field) {
    ascending = sort == field ? !ascending : field != SortField.size;
    sort = field;
  }

  List<AppEntry> apply(List<AppEntry> apps, Set<String> selection) {
    final terms = search.toLowerCase().trim().split(RegExp(r'\s+'));
    final result = apps.where((app) {
      if (selectedOnly ? !selection.contains(app.id) : !app.matches(filter)) {
        return false;
      }

      if (search.isEmpty) {
        return true;
      }

      final haystack = '${app.name} ${app.id} ${app.version}'.toLowerCase();

      return terms.every(haystack.contains);
    }).toList();
    result.sort((a, b) {
      final comparison = switch (sort) {
        SortField.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        SortField.package => a.id.compareTo(b.id),
        SortField.version => (int.tryParse(a.versionCode) ?? 0).compareTo(
          int.tryParse(b.versionCode) ?? 0,
        ),
        SortField.size => a.bytes.compareTo(b.bytes),
      };

      return comparison == 0 ? a.id.compareTo(b.id) : (ascending ? comparison : -comparison);
    });

    return result;
  }
}

class PermissionInfo {
  const PermissionInfo(this.name, this.granted);

  final String name;
  final bool granted;

  static List<PermissionInfo> parse(String dump, int user) {
    final result = <String, bool>{};
    var inUser = false;
    var runtime = false;

    for (final raw in const LineSplitter().convert(dump)) {
      final line = raw.trim();

      if (line.startsWith('User ')) {
        inUser = line.startsWith('User $user:');
        runtime = false;
      }

      if (!inUser) {
        continue;
      }

      if (line == 'runtime permissions:') {
        runtime = true;
      } else if (runtime) {
        final m = RegExp(r'^([\w.]+): granted=(true|false)').firstMatch(line);

        if (m != null && validPackage(m[1]!)) {
          result[m[1]!] = m[2] == 'true';
        } else if (line.isNotEmpty) {
          runtime = false;
        }
      }
    }

    return result.entries.map((e) => PermissionInfo(e.key, e.value)).toList();
  }
}

class ProcessEntry {
  const ProcessEntry(this.pid, this.user, this.memory, this.name);

  final String pid;
  final String user;
  final String name;
  final int memory;

  static List<ProcessEntry> parse(String data) {
    final list = <ProcessEntry>[];

    for (final row in const LineSplitter().convert(data)) {
      final fields = row.trim().split(RegExp(r'\s+'));

      if (fields.length < 4 || int.tryParse(fields[0]) == null) {
        continue;
      }

      list.add(
        ProcessEntry(fields[0], fields[1], (int.tryParse(fields[2]) ?? 0) * 1024, fields[3]),
      );
    }

    return list..sort((a, b) => b.memory.compareTo(a.memory));
  }
}

String formatBytes(int bytes, {bool compact = false}) {
  if (bytes <= 0) {
    return '—';
  }

  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var size = bytes.toDouble();
  var unit = 0;

  while (size >= 1024 && unit < units.length - 1) {
    size /= 1024;
    unit++;
  }

  final digits = unit == 0 || size >= 100 || (compact && size >= 10) ? 0 : 1;

  return '${size.toStringAsFixed(digits)} ${units[unit]}';
}

Set<String> readPreset(String contents) {
  final result = <String>{};

  for (final line in const LineSplitter().convert(contents.replaceFirst('\ufeff', ''))) {
    final id = line.split('#').first.trim().replaceFirst(RegExp(r'^package:'), '').trim();

    if (id.isNotEmpty && validPackage(id)) {
      result.add(id);
    }
  }

  return result;
}

String writePreset(Iterable<String> packages) =>
    '# Open ADB Manager • Android packages\n${(packages.toSet().toList()..sort()).join('\n')}\n';
