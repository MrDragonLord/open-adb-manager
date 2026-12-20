import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:path/path.dart' as p;

const languages = {'ru': 'Русский', 'en': 'English', 'de': 'Deutsch', 'es': 'Español'};

enum Appearance { dark, light, system }

class Preferences {
  Preferences({
    String? language,
    this.appearance = Appearance.dark,
    this.adb = '',
    this.scrcpy = '',
    this.poll = true,
    this.icons = true,
    this.compact = false,
    this.catalog = true,
    this.confirmStops = true,
    this.rememberAddresses = false,
    List<String>? addresses,
    List<String>? favorites,
  }) : language = language ?? defaultLanguage(),
       addresses = addresses ?? [],
       favorites =
           favorites ??
           ['getprop ro.build.version.release', 'dumpsys battery', 'wm size', 'df -h /data'];

  String language;
  Appearance appearance;
  String adb;
  String scrcpy;
  bool poll;
  bool icons;
  bool compact;
  bool catalog;
  bool confirmStops;
  bool rememberAddresses;
  final List<String> favorites;
  final List<String> addresses;

  static String defaultLanguage() {
    final locale = PlatformDispatcher.instance.locale.languageCode;

    return languages.containsKey(locale) ? locale : 'en';
  }

  static Preferences fromJson(Map<String, Object?> source) {
    String value(String key) => source[key] is String ? source[key]! as String : '';

    bool flag(String key, bool fallback) => source[key] is bool ? source[key]! as bool : fallback;

    List<String>? strings(String key) {
      final list = source[key];

      return list is List<Object?> ? list.whereType<String>().toList() : null;
    }

    final lang = value('language');
    final remember = flag('rememberAddresses', false);

    return Preferences(
      language: languages.containsKey(lang) ? lang : null,
      appearance:
          Appearance.values.where((v) => v.name == value('appearance')).firstOrNull ??
          Appearance.dark,
      adb: value('adb'),
      scrcpy: value('scrcpy'),
      poll: flag('poll', true),
      icons: flag('icons', true),
      compact: flag('compact', false),
      catalog: flag('catalog', !source.containsKey('catalog')),
      confirmStops: flag('confirmStops', true),
      favorites: strings('favorites'),
      rememberAddresses: remember,
      addresses: remember ? strings('addresses') : null,
    );
  }

  Map<String, Object?> toJson() => {
    'language': language,
    'appearance': appearance.name,
    'adb': adb,
    'scrcpy': scrcpy,
    'poll': poll,
    'icons': icons,
    'compact': compact,
    'catalog': catalog,
    'confirmStops': confirmStops,
    'favorites': favorites,
    'rememberAddresses': rememberAddresses,
    if (rememberAddresses) 'addresses': addresses,
  };
}

class PreferenceStore {
  PreferenceStore(this.file);

  final File file;
  Future<void> _tail = Future.value();

  static PreferenceStore local() {
    final env = Platform.environment;
    final home = env['HOME'] ?? env['USERPROFILE'] ?? Directory.current.path;
    final dir = Platform.isWindows
        ? env['APPDATA'] ?? p.join(home, 'AppData', 'Roaming')
        : Platform.isMacOS
        ? p.join(home, 'Library', 'Application Support')
        : env['XDG_CONFIG_HOME'] ?? p.join(home, '.config');

    return PreferenceStore(File(p.join(dir, 'Open ADB Manager', 'settings.json')));
  }

  Future<Preferences> load() async {
    try {
      final Object? json = jsonDecode(await file.readAsString());

      if (json is Map<String, Object?>) {
        return Preferences.fromJson(json);
      }
    } on FileSystemException {
      // The first launch has no preferences file.
    } on FormatException {
      // Leave malformed settings intact until the user next saves.
    }

    return Preferences();
  }

  Future<void> save(Preferences preferences) {
    final data = const JsonEncoder.withIndent('  ').convert(preferences.toJson());
    final write = _tail.then((_) async {
      await file.parent.create(recursive: true);
      final staging = File('${file.path}.$pid.tmp');
      await staging.writeAsString(data, flush: true);
      await staging.rename(file.path);
    });
    _tail = write.catchError((Object _) {});

    return write;
  }
}
