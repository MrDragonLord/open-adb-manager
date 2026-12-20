# Working on Open ADB Manager

## Build

The desktop app uses Flutter 3.50.3 and Dart 3.14.3. Keep `pubspec.lock` in
version control. Use Windows or Linux for the builds below.

| Target | Build tools | Release command | Output directory |
| --- | --- | --- | --- |
| Windows x64 | Visual Studio with Desktop development with C++, Windows SDK, Developer Mode for plugin symlinks | `flutter build windows --release` | `build/windows/x64/runner/Release` |
| Linux x64 | Clang, CMake, Ninja, pkg-config, GTK 3 headers | `flutter build linux --release` | `build/linux/x64/release/bundle` |
| macOS universal | Ubuntu 24.04 x64, Swift 6.4, xtool 2.0.0-beta.4 | `bash tool/package_macos.sh` | `dist` |

From the repository root, run these commands before building.

```sh
flutter doctor -v
flutter pub get --enforce-lockfile
flutter gen-l10n
```

For the edit loop, use `flutter run -d windows` or `flutter run -d linux`.
For UI work without a phone, use the test device in
[`tool/sample_device.dart`](tool/sample_device.dart) with `flutter test test/widget_test.dart`.

Ship the entire release directory on Windows and Linux. The executable loads
native plugins, fonts and the Dart runtime from adjacent files. Run
`./tool/package_windows.ps1` in PowerShell or `bash tool/package_linux.sh`
on Linux to put the archives in `dist`.

The desktop build already includes `assets/device/catalog.dex`. It doesn't
require a Java compiler or an Android SDK. To connect a real device, install
Android SDK Platform-Tools. The desktop app does not bundle `adb`, `fastboot`
or `scrcpy`.

### Build for macOS on Linux

This build runs on Ubuntu 24.04 x86-64, including WSL. Keep the checkout on
the Linux filesystem so framework symlinks and executable bits survive.
Use Flutter 3.50.3, Swift 6.4 with `swift-format`, Python 3.12 and these
command-line tools.

```sh
sudo apt-get install curl git cpio libncurses6 unzip zip
bash tool/package_macos.sh
```

The first run builds two Dart precompilers from the pinned SDK revision. It
uses one compiler job by default. To change the limit, set `BUILD_JOBS`. The
precompilers are cached under `~/.cache/open-adb-manager/precompilers`.

Use a macOS SDK on a host covered by the applicable Apple terms. Set
`XTL_XCODE_APP` to an existing Xcode bundle or `APPLE_CLT_PACKAGES` to a
directory with the two Command Line Tools 26.6 packages. Without either
variable the script fetches the pinned packages from Apple's software update
servers, verifies their SHA-256 digests and extracts them in a temporary
directory. The app archive contains no SDK.

Flutter builds the assets for Darwin. The Linux precompilers produce macOS
Dart snapshots. The script runs `xtool dev build` on
[the Swift package](macos/xtool/Package.swift) for `arm64-apple-macosx` and
`x86_64-apple-macosx`. It merges the executables with `lipo` and ad hoc signs
the app. The ZIP targets macOS 12+ on Apple silicon and Intel. It has no
Developer ID signature or notarization.

Run **Build macOS on Linux** manually under **Actions** to build the same
ZIP on an Ubuntu runner. The workflow verifies the archive without launching
macOS. Test the app on both architectures before publishing a release.

## Before opening a pull request

```sh
dart run tool/format.dart
dart run tool/format.dart --check
flutter analyze --no-pub --fatal-infos
flutter test --no-pub
```

The formatter runs `dart format` at 100 columns, then uses the Dart syntax
tree to separate methods and blocks with blank lines. It leaves string
contents and comments alone. The VS Code workspace enables format on save.
**Run Build Task** runs both formatting passes.

To enable the local checks in a clone, run `git config --local core.hooksPath .githooks`.
If `dart` isn't on your PATH, set `git config --local openadb.dart /absolute/path/to/dart`.
The pre-commit hook checks formatting and static analysis on the working tree.
The desktop workflow runs the test suite and builds Windows and Linux.
The separate macOS workflow only runs when started manually.

## Test with Android

```sh
adb devices -l
dart run tool/device_check.dart SERIAL
```

Replace `SERIAL` with a device listed as `device`. This check reads device
information, APK sizes, package states and processes. It doesn't push the
reader, install apps or change settings.

For a full package round trip, use a disposable Android 13+ emulator with
the owner profile active. With JDK 21, the Android SDK and Build Tools on the
host, run `dart run tool/emulator_check.dart emulator-5554` using the serial
of that emulator. The tool builds an empty APK with a temporary signing key.
It exercises permission changes, disable, enable, export, clear, uninstall and
reinstall on that APK only. It refuses to overwrite an existing test package.

## Rebuild the optional reader

The source is [Catalog.java](device/src/org/openadb/manager/Catalog.java).
Set `ANDROID_HOME` or `ANDROID_SDK_ROOT` to the Android SDK directory.
CI uses JDK 21, `CATALOG_PLATFORM=android-36.1` and
`CATALOG_BUILD_TOOLS=37.0.0`. With no version overrides the build script
selects installed tools.

```sh
sdkmanager "platforms;android-36.1" "build-tools;37.0.0"
dart run tool/build_catalog.dart
git diff --exit-code -- assets/device/catalog.dex
```

When changing the reader, format it with google-java-format 1.28.0 and commit
the matching DEX. Compilation treats Java warnings as errors. The last command
above checks reproducibility after a clean checkout.

The reader runs once in the ADB shell and prints one JSON record per package.
It reads labels, icons, versions and the size of the base APK and splits.
Some Android builds restrict the framework calls it uses. Standard package
management and base APK sizes work independently of the reader.

## Translations and screenshots

Use [app_en.arb](lib/l10n/app_en.arb) as the source for keys. Update every
locale, run `flutter gen-l10n` and check the smallest desktop window at
860 × 560. Keep generated localization files out of the repository.

Run `flutter test tool/render.dart` to regenerate the launcher icons and write
layout previews to `.local/`. The previews use sample data.

The README screenshots show the Linux release with app names and icons
recorded on an Android 14 emulator. For new screenshots, use a clean emulator,
wait for the icons to load and check each locale. Keep personal package names,
device serial numbers and local paths out of screenshots and bug reports.
