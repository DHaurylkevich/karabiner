import SwiftUI
import AppKit

struct ContentView: View {
    private let sampleText = "Текст из радиального меню"
    private let menuController = RadialController()

    private var menuItems: [RadialMenuItem] {
        [
            RadialMenuItem(
                title: "Копировать",
                icon: "doc.on.doc"
            ) {
                let pasteboard = NSPasteboard.general

                pasteboard.clearContents()
                pasteboard.setString(
                    sampleText,
                    forType: .string
                )
            },

            RadialMenuItem(
                title: "Очистить",
                icon: "trash"
            ) {
                NSPasteboard.general.clearContents()
            }
        ]
    }

    var body: some View {
        VStack(spacing: 16) {

            Text("Radial Menu")
                .font(.title2.weight(.semibold))

            Text("Демонстрация радиального меню macOS")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button {
                menuController.toggle(items: menuItems)
            } label: {
                Label(
                    "Открыть меню",
                    systemImage: "circle.grid.2x2"
                )
            }
            .buttonStyle(.borderedProminent)

            Text("Два пункта меню задаются массивом.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(
            minWidth: 360,
            minHeight: 220
        )
    }
}
