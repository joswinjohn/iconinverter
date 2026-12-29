import AppKit
import IconInverterCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: MainWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMenu()
        do {
            let library = try Library()
            controller = MainWindowController(library: library)
            controller?.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
            if let warning = library.loadWarning { controller?.show(IconError(warning)) }
        } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
        }
    }

    // Pick up updates that happened while the window was in the background.
    func applicationDidBecomeActive(_ notification: Notification) { controller?.reload() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    private func makeMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [NSMenuItem]) {
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            let holder = NSMenuItem()
            holder.submenu = menu
            main.addItem(holder)
        }
        func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
            NSMenuItem(title: title, action: action, keyEquivalent: key)
        }
        submenu("IconInverter", [
            item("About IconInverter", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
            .separator(),
            item("Hide IconInverter", #selector(NSApplication.hide(_:)), "h"),
            item("Quit IconInverter", #selector(NSApplication.terminate(_:)), "q"),
        ])
        submenu("File", [
            item("Add App…", #selector(MainWindowController.addApp(_:)), "o"),
            item("Refresh", #selector(MainWindowController.refresh(_:)), "r"),
            item("Reapply Reverted Icons", #selector(MainWindowController.reapplyReverted(_:)), "R"),
            .separator(),
            item("Close", #selector(NSWindow.performClose(_:)), "w"),
        ])
        return main
    }
}
