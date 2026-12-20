import 'package:open_adb_manager/core/adb.dart';
import 'package:open_adb_manager/core/commands.dart';
import 'package:open_adb_manager/core/models.dart';

/// An in-memory device for widget tests and documentation screenshots.
/// The application never imports this file.
class SampleAdb extends Adb {
  SampleAdb() : super(_NoCommands());

  late final _phone = _SamplePhone(this);

  @override
  Future<List<Device>> devices() async => [previewDevice];

  @override
  Future<Phone> attach(Device device) async => _phone;
}

class _NoCommands implements CommandRunner {
  @override
  Future<Output> run(List<String> args, {Duration? timeout, String? input}) {
    throw UnsupportedError('Unexpected device command in test');
  }
}

class _SamplePhone extends Phone {
  _SamplePhone(Adb client) : super(client, previewDevice, 0);

  final _entries = previewApps();

  @override
  Future<DeviceInfo> information() async => previewInfo;

  @override
  Future<List<AppEntry>> apps([Map<String, AppDetails> details = const {}]) async =>
      List.of(_entries);

  @override
  Future<String> act(PackageAction action, String id, {bool keepData = false}) async {
    final index = _entries.indexWhere((app) => app.id == id);
    final app = _entries[index];

    _entries[index] = switch (action) {
      PackageAction.enable => app.update(disabled: false),
      PackageAction.disable => app.update(disabled: true),
      PackageAction.uninstall => app.update(installed: false, disabled: false),
      PackageAction.restore => app.update(installed: true),
      _ => throw UnsupportedError(action.name),
    };

    return '';
  }
}

const previewDevice = Device('USB-01', 'device', model: 'Pixel 9 Pro');
const previewInfo = DeviceInfo(
  brand: 'Google',
  model: 'Pixel 9 Pro',
  release: '15',
  sdk: '35',
  abi: 'arm64-v8a',
  build: 'AP3A.241105.008',
  hardware: 'Tensor G4',
  resolution: '1280x2856',
  density: '480',
  memoryTotal: 12884901888,
  memoryUsed: 5402263552,
  diskTotal: 274877906944,
  diskUsed: 94655578112,
  battery: 84,
);

List<AppEntry> previewApps() {
  const data = <(String, String, String, double, bool)>[
    ('Aegis', 'com.beemdevelopment.aegis', '3.3.2', 12.3, false),
    ('Android Auto', 'com.google.android.projection.gearhead', '14.4.1', 62.8, true),
    ('Android System', 'android', '15', 45.7, true),
    ('Android System WebView', 'com.google.android.webview', '136.0.7103', 171.3, true),
    ('Audio Recorder', 'org.fossify.voicerecorder', '1.2.0', 8.4, false),
    ('Aurora Store', 'com.aurora.store', '4.7.2', 11.9, false),
    ('Bluetooth', 'com.android.bluetooth', '15', 6.2, true),
    ('Breezy Weather', 'org.breezyweather', '5.4.2', 18.7, false),
    ('Calculator', 'com.android.calculator2', '8.6.1', 4.1, true),
    ('Calendar', 'com.android.calendar', '15', 23.5, true),
    ('Camera', 'com.android.camera2', '9.7.1', 96.3, true),
    ('Clock', 'com.android.deskclock', '7.9.4', 7.9, true),
    ('Contacts', 'com.android.contacts', '4.52.0', 8.8, true),
    ('Device Health Services', 'com.google.android.apps.turbo', '1.29', 15.3, true),
    ('Digital Wellbeing', 'com.google.android.apps.wellbeing', '1.22.1', 36.2, true),
    ('Download Manager', 'com.android.providers.downloads', '15', 0.85, true),
    ('F-Droid', 'org.fdroid.fdroid', '1.22.0', 11.2, false),
    ('Files', 'com.android.documentsui', '15', 6.7, true),
    ('Firefox', 'org.mozilla.firefox', '135.2.0', 151.2, false),
    ('Gallery', 'org.fossify.gallery', '1.6.0', 17.5, false),
    ('K-9 Mail', 'com.fsck.k9', '9.0', 21.8, false),
    ('Maps', 'app.organicmaps', '2025.05', 63.1, false),
    ('Messages', 'com.android.messaging', '1.0', 22.4, true),
    ('Music', 'com.android.music', '1.5', 6.6, true),
    ('NewPipe', 'org.schabi.newpipe', '0.27.5', 11.2, false),
    ('Notes', 'org.fossify.notes', '1.2.1', 8.8, false),
    ('Phone', 'com.android.dialer', '15', 42.3, true),
    ('Pixel Launcher', 'com.google.android.apps.nexuslauncher', '15', 39.5, true),
    ('Podcasts', 'de.danoeh.antennapod', '3.6.0', 21.3, false),
    ('Print Spooler', 'com.android.printspooler', '15', 0.7, true),
    ('Settings', 'com.android.settings', '15', 32.2, true),
    ('Signal', 'org.thoughtcrime.securesms', '7.40.1', 91.7, false),
    ('System UI', 'com.android.systemui', '15', 24.5, true),
    ('VLC', 'org.videolan.vlc', '3.6.1', 45.5, false),
    ('Voice Search', 'com.android.voicesearch', '15', 13.5, true),
    ('Wallpaper Picker', 'com.android.wallpaperpicker', '15', 7.1, true),
    ('YouTube Music', 'com.google.android.apps.youtube.music', '8.11', 106.6, true),
  ];

  return [
    for (final (name, id, version, mb, system) in data)
      AppEntry(
        id,
        system: system,
        versionCode: version.split('.').first,
        disabled: name == 'Android Auto' || name == 'Print Spooler',
        installed: name != 'Voice Search' && name != 'YouTube Music',
        path: '${system ? '/system' : '/data'}/app/$id/base.apk',
        details: AppDetails(name: name, version: version, bytes: (mb * 1024 * 1024).round()),
      ),
  ];
}
