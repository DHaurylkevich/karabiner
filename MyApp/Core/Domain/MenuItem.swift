import UniformTypeIdentifiers

protocol MenuItem {
    var id: String { get }
    var title: String { get }
    var icon: String { get }
}

protocol Tappable: MenuItem {
    func tap() async throws
}

protocol FileAccepting: MenuItem {
    var allowedTypes: [UTType] { get }
    func handle(_ files: [URL]) async throws
}

protocol MenuModule {
    var items: [any MenuItem] { get }
}
