import SwiftUI

struct RedactionEditorLayout<Main: View, Sidebar: View, Footer: View>: View {
    let title: String
    let subtitle: String
    @Binding var showOriginal: Bool
    let statusMessage: String?
    var minWidth: CGFloat = 640
    var minHeight: CGFloat = 420

    @ViewBuilder let main: () -> Main
    @ViewBuilder let sidebar: () -> Sidebar
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                header
                main()
            }
            .padding(16)

            Divider()

            VStack(alignment: .leading, spacing: 14) {
                sidebar()

                Spacer(minLength: 0)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                VStack(spacing: 8) {
                    footer()
                }
            }
            .padding(16)
            .frame(width: 280)
        }
        .frame(minWidth: minWidth, minHeight: minHeight)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("", selection: $showOriginal) {
                Text("Скрыто").tag(false)
                Text("Оригинал").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 170)
        }
    }
}
