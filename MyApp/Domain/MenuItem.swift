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

extension FileAccepting {
    func accepts(_ url: URL) -> Bool {
        guard let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType
        else { return false }
        return allowedTypes.contains { type.conforms(to: $0) }
    }
}
