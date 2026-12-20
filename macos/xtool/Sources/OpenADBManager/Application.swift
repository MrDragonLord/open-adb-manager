import AppKit
import FlutterMacOS

@main
enum Application {
  @MainActor
  static func main() {
    let app = NSApplication.shared
    let delegate = AppDelegate()

    app.delegate = delegate
    app.setActivationPolicy(.regular)
    app.mainMenu = makeMenu()

    let controller = FlutterViewController(project: FlutterDartProject())
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1280, height: 780),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )

    window.isReleasedWhenClosed = false
    window.title = "Open ADB Manager"
    window.contentMinSize = NSSize(width: 860, height: 560)
    window.contentViewController = controller
    window.center()
    window.setFrameAutosaveName("MainWindow")
    delegate.mainFlutterWindow = window

    RegisterGeneratedPlugins(registry: controller)
    window.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)

    withExtendedLifetime((delegate, window)) {
      app.run()
    }
  }
}

private final class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
