import Foundation

struct RadialMenuItem: Identifiable {
    let id: String
    let title: String
    let icon: String
    let action: () -> Void

    init(title: String, icon: String, action: @escaping () -> Void) {
        self.id = title
        self.title = title
        self.icon = icon
        self.action = action
    }
}
