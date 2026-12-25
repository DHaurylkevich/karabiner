import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let radialController = RadialController()
    private let hotKeyService = HotKeyService()
    
    private let modules : [any ModuleContainer] = [RedactionModule(), DemoModule()]
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKeyService.register { [weak self] in
            self?.showMenu()
        }
    }
    
    func showMenu() {
        radialController.toggle(items: modules.flatMap{ $0.items })
    }
}
