import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let radianController = RadialController()
    private let hotKeyService = HotKeyService()
    
    private let modules : [any ModuleContainer] = [RedactionModule(), DemoModule()]
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKeyService.register { [weak self] in
            self?.showMenu()
        }
    }
    
    func showMenu() {
        radianController.toggle(items: modules.flatMap{ $0.items })
    }
}
