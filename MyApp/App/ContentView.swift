import SwiftUI

struct ContentView: View {
    @State private var menuController = RadialMenuController()

    private var sampleItems: [RadialMenuItem] {
        [
            RadialMenuItem(title: "Копировать", symbolName: "doc.on.doc") {
                print("Копировать")
            },
            RadialMenuItem(title: "Вырезать", symbolName: "scissors") {
                print("Вырезать")
            },
            RadialMenuItem(title: "Вставить", symbolName: "doc.on.clipboard") {
                print("Вставить")
            },
            RadialMenuItem(title: "Удалить", symbolName: "trash") {
                print("Удалить")
            }
        ]
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Karabiner")
                .font(.headline)

            Button("Открыть меню") {
                menuController.show(items: sampleItems)
            }
        }
        .padding(32)
    }
}
