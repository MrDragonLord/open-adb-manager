# Open ADB Manager — Android App Manager & Debloater

English · [Русский](docs/README.ru.md) · [Deutsch](docs/README.de.md) · [Español](docs/README.es.md)

Manage Android apps over USB or Wi-Fi from Windows, Linux or macOS.
Find an app by package name, disable it for the current Android user or
save a list of packages to review on another phone.

**[Download for Windows, Linux or macOS](https://github.com/MrDragonLord/open-adb-manager/releases/latest)** · [Build from source](CONTRIBUTING.md#build)

![App list with package names, versions and APK sizes](docs/screenshots/apps-en.png)

## First connection

1. Extract the entire archive for your system.
   Run `OpenADBManager.exe` on Windows, `./open-adb-manager` on Linux or
   `Open ADB Manager.app` on macOS 12+ (Apple silicon and Intel).
   Debian and Ubuntu users can also install the `.deb` package.
2. Install [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools).
   If the app can't find `adb`, select it under **Settings → External tools**.
3. Turn on **USB debugging** in the phone's developer options. Connect a data
   cable, unlock the phone and approve the computer. The app list loads automatically.

For Android 11 or later, **Connect via Wi-Fi → Pair** accepts the address,
port and six-digit code from **Pair device with pairing code** on the phone.
For **Connect**, use the port on the main **Wireless debugging** screen.
The two ports usually differ.

## Try disabling one app

Select a package you recognize, choose **Disable → Apply** and check the
package name in the confirmation. To undo it, open **Disabled**, select the
same package and choose **Enable**.

**Save preset** writes a text file with one package name per line. **Load preset**
selects matching packages so you can review them before applying any changes.

> [!WARNING]
> Disabling a system component can break the launcher, keyboard or network.
> **Save APK** saves the installer, without accounts or app data.
> **Restore** only works while Android still has a copy of the package.

## Beyond the app list

- Drop an APK or a device-specific split set onto the window to install it.
  Split exports use `.apks`. OBB files and automatic variant selection are unsupported.
- To install the same files on another phone, use **Install APK → Save APK list**.
  Keep the `.apklist` with the installers. Drop it onto the window to review the queue.
- Use **Tools** for screenshots, screen recording, display settings and processes.
  Live mirroring requires a separate `scrcpy` executable.
- Use **Console** to run commands and filter logcat. Check the target serial
  before running a command.

Open ADB Manager has no accounts, ads, analytics or paid features.

To show app icons and names, Open ADB Manager copies a small
[reader](device/src/org/openadb/manager/Catalog.java) to the phone when you
connect, runs it through ADB and removes it afterward. To skip this step,
turn off **Load metadata on every connection** in **Settings**.

[Build, test and translate](CONTRIBUTING.md) · [MIT license](LICENSE)
