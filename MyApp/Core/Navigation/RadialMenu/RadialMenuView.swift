import SwiftUI

struct RadialMenuView: View {
    let items: [RadialMenuItem]
    let onClose: () -> Void

    @State private var hoveredItemId: String?
    @State private var isAppeared = false

    private typealias Tokens = RadialTokens
    private typealias Colors = RadialColors

    private let innerRadiusRatio = Tokens.innerHoleRatio
    private let outerRadius = Tokens.outerRadius

    private var hoveredItem: RadialMenuItem? {
        guard let hoveredItemId else { return nil }
        return items.first { $0.id == hoveredItemId }
    }

    var body: some View {
        VStack(spacing: Tokens.spacing) {
            ZStack {
                Circle()
                    .fill(Colors.face)

                segmentsView

                Circle()
                    .strokeBorder(Colors.border, lineWidth: Tokens.ringBorderWidth)

                Circle()
                    .inset(by: outerRadius - Tokens.centerButtonDiameter / 2 - 6)
                    .stroke(Colors.muted, lineWidth: Tokens.borderWidth)

                CenterButton(
                    diameter: Tokens.centerButtonDiameter,
                    onTap: onClose
                )
            }
            .padding(Tokens.menuPadding)
            .frame(width: Tokens.menuDiameter, height: Tokens.menuDiameter)

            Color.clear
                .frame(height: Tokens.labelStripHeight)
                .overlay {
                    hoveredLabelPill
                }
        }
        .frame(width: Tokens.panelWidth, height: Tokens.panelHeight)
        .scaleEffect(isAppeared ? 1 : Tokens.appearScale)
        .opacity(isAppeared ? 1 : 0)
        .onAppear {
            withAnimation(Tokens.appearAnimation) {
                isAppeared = true
            }
        }
    }

    @ViewBuilder
    private var hoveredLabelPill: some View {
        if let hoveredItem {
            Text(hoveredItem.title.uppercased())
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(Colors.tooltipText)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .overlay {
                    Rectangle()
                        .strokeBorder(Colors.border, lineWidth: Tokens.borderWidth)
                }
        }
    }

    private var segmentsView: some View {
        ZStack {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                SegmentView(
                    item: item,
                    index: index,
                    totalCount: items.count,
                    outerRadius: outerRadius,
                    innerRadiusRatio: innerRadiusRatio,
                    isHovered: hoveredItemId == item.id,
                    onTap: {
                        item.action()
                        onClose()
                    },
                    onHoverChange: { isHovering in
                        if isHovering {
                            hoveredItemId = item.id
                        } else if hoveredItemId == item.id {
                            hoveredItemId = nil
                        }
                    }
                )
            }
        }
    }
}

#Preview("Radial menu") {
    RadialMenuView(
        items: [
            RadialMenuItem(title: "Копировать", icon: "doc.on.doc") {},
            RadialMenuItem(title: "Очистить", icon: "trash") {}
        ],
        onClose: {}
    )
    .padding(40)
    .background(Color(nsColor: .darkGray))
}
