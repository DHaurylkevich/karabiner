import UniformTypeIdentifiers

@MainActor
protocol MenuItem {
    var id: String { get }
    var title: String { get }
    var icon: String { get }
}

@MainActor
protocol Tappable: MenuItem {
    func tap() async throws
}

@MainActor
protocol FileAccepting: MenuItem {
    var allowedTypes: [UTType] { get }
    func handle(_ files: [URL]) async throws
}
