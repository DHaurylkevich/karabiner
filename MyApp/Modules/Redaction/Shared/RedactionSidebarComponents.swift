import SwiftUI

struct RedactionStylePicker<Style: CaseIterable & Identifiable & Hashable>: View
where Style.AllCases: RandomAccessCollection {
    let title: String
    @Binding var selection: Style
    let label: (Style) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))

            Picker("", selection: $selection) {
                ForEach(Style.allCases) { style in
                    Text(label(style)).tag(style)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }
}

struct RedactionListHeader: View {
    let title: String
    let count: Int
    let allEnabled: Bool
    let onToggleAll: () -> Void

    var body: some View {
        HStack {
            Text("\(title) (\(count))")
                .font(.subheadline.weight(.semibold))

            Spacer()

            if count > 0 {
                Button(allEnabled ? "Снять все" : "Выбрать все", action: onToggleAll)
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct RedactionListRow: View {
    let isEnabled: Binding<Bool>
    let categoryTitle: String?
    let label: String
    var isMonospaced = true
    var isStrikethrough = false
    var isSelected = false
    var showDelete = true
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Toggle("", isOn: isEnabled)
                .toggleStyle(.checkbox)
                .labelsHidden()

            VStack(alignment: .leading, spacing: 1) {
                if let categoryTitle {
                    Text(categoryTitle)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(label)
                    .font(.system(size: 12, design: isMonospaced ? .monospaced : .default))
                    .strikethrough(isStrikethrough)
                    .foregroundStyle(isStrikethrough ? .secondary : .primary)
                    .lineLimit(1)
            }

            Spacer()

            if showDelete {
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(isSelected ? .red : .secondary)
                .help("Удалить")
            }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 4)
        .background(
            isSelected ? Color.accentColor.opacity(0.14) : Color.clear,
            in: RoundedRectangle(cornerRadius: 4)
        )
        .contentShape(Rectangle())
    }
}

struct RedactionRectList: View {
    let rects: [RedactionRect]
    @Binding var selectedRectId: UUID?
    @Binding var hoveredRectId: UUID?
    let isEnabledBinding: (UUID) -> Binding<Bool>
    let onDelete: (UUID) -> Void

    var body: some View {
        List {
            ForEach(rects) { rect in
                let isSelected = rect.id == selectedRectId
                RedactionListRow(
                    isEnabled: isEnabledBinding(rect.id),
                    categoryTitle: rect.isManual ? nil : rect.category.title,
                    label: rect.label,
                    isMonospaced: !rect.isManual,
                    isStrikethrough: !rect.isManual && rect.isEnabled,
                    isSelected: isSelected,
                    onDelete: { onDelete(rect.id) }
                )
                .onTapGesture {
                    selectedRectId = isSelected ? nil : rect.id
                }
                .onHover { hovering in
                    if hovering {
                        hoveredRectId = rect.id
                    } else if hoveredRectId == rect.id {
                        hoveredRectId = nil
                    }
                }
            }
        }
        .listStyle(.bordered)
    }
}
