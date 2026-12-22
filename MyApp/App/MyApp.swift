import SwiftUI
import AppKit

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
