import AppKit

@MainActor
func makeMenu() -> NSMenu {
  let menu = NSMenu()
  let application = NSMenu(title: "Open ADB Manager")
  let edit = NSMenu(title: NSLocalizedString("Edit", comment: "Edit menu"))
  let window = NSMenu(title: NSLocalizedString("Window", comment: "Window menu"))

  func add(_ parent: NSMenu, _ title: String, _ selector: Selector, _ key: String) {
    parent.addItem(
      withTitle: NSLocalizedString(title, comment: ""),
      action: selector,
      keyEquivalent: key
    )
  }

  add(application, "Hide Open ADB Manager", #selector(NSApplication.hide(_:)), "h")
  application.addItem(.separator())
  add(application, "Quit Open ADB Manager", #selector(NSApplication.terminate(_:)), "q")

  add(edit, "Undo", Selector(("undo:")), "z")
  add(edit, "Redo", Selector(("redo:")), "Z")
  edit.addItem(.separator())
  add(edit, "Cut", #selector(NSText.cut(_:)), "x")
  add(edit, "Copy", #selector(NSText.copy(_:)), "c")
  add(edit, "Paste", #selector(NSText.paste(_:)), "v")
  add(edit, "Select All", #selector(NSText.selectAll(_:)), "a")

  add(window, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
  add(window, "Zoom", #selector(NSWindow.performZoom(_:)), "")
  add(window, "Close", #selector(NSWindow.performClose(_:)), "w")

  for submenu in [application, edit, window] {
    let item = NSMenuItem()
    item.submenu = submenu
    menu.addItem(item)
  }

  NSApp.windowsMenu = window

  return menu
}
