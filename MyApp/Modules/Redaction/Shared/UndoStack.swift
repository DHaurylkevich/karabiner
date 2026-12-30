import Foundation

struct UndoStack<Snapshot> {
    private var entries: [Snapshot] = []
    let maxDepth: Int

    init(maxDepth: Int = 30) {
        self.maxDepth = maxDepth
    }

    var canUndo: Bool {
        !entries.isEmpty
    }

    mutating func record(_ snapshot: Snapshot) {
        entries.append(snapshot)
        if entries.count > maxDepth {
            entries.removeFirst()
        }
    }

    mutating func pop() -> Snapshot? {
        entries.popLast()
    }
}
