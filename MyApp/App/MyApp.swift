import SwiftUI
import AppKit

enum MenuItems {
    static let all: [RadialMenuItem] = [
        RadialMenuItem(title: "Копировать", icon: "doc.on.doc") {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString("Текст из радиального меню", forType: .string)
        },
        RadialMenuItem(title: "Очистить", icon: "trash") {
            NSPasteboard.general.clearContents()
        }
    ]
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let radianController = RadialController()
    private let hotKeyService = HotKeyService()
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKeyService.register { [weak self] in
            self?.showMenu()
        }
    }

    func showMenu() {
        radianController.toggle(items: MenuItems.all)
    }
}

@main struct MyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    
    var body: some Scene {
        MenuBarExtra("RadialMenu", systemImage: "circle.grid.2x2") {
            Button("Open"){ appDelegate.showMenu() }
            Divider()
            Button("Exite") { NSApplication.shared.terminate(nil) }
        }
    }
}
