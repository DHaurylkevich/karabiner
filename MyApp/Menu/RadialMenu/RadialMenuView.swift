import SwiftUI

struct RadialMenuView: View {
    let items: [any MenuItem]
    let onClose: () -> Void
    
    @State private var hoveredItemId: String?
    @State private var isAppeared = false
    
    private let dispatcher: RadialMenuDispatcher = RadialMenuDispatcher()
    
    private typealias Tokens = RadialTokens
    private typealias Colors = RadialColors
    
    private let innerRadiusRatio = Tokens.innerHoleRatio
    private let outerRadius = Tokens.outerRadius
    
    private var hoveredItem: (any MenuItem)? {
        guard let hoveredItemId else { return nil }
        return items.first { $0.id == hoveredItemId }
    }
    
    var body: some View {
        VStack(spacing: Tokens.spacing) {
            ZStack {
                //                Circle()
                //                    .fill(Colors.face)
                
                segmentsView
                
                Circle()
                    .strokeBorder(Colors.border, lineWidth: Tokens.ringBorderWidth)
                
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
                .background(Colors.face)
                .overlay {
                    Rectangle()
                        .strokeBorder(Colors.border, lineWidth: Tokens.borderWidth)
                }
        }
    }
    
    private var segmentsView: some View {
        ZStack {
            ForEach(
                Array(items.enumerated()), id: \.element.id
            )
            { index, item in
                makeSegment(for: item, index: index)
            }
        }
    }
    
    @ViewBuilder
    private func makeSegment(for item: any MenuItem, index : Int) -> some View{
        let onHover: (Bool) -> Void = { isHovering in
            if isHovering {
                hoveredItemId = item.id
            } else if hoveredItemId == item.id {
                hoveredItemId = nil
            }
        }
        
        let segment = SegmentView(
            item: item,
            index: index,
            totalCount: items.count,
            outerRadius: outerRadius,
            innerRadiusRatio: innerRadiusRatio,
            isHovered: hoveredItemId == item.id,
            onTap: {
                dispatcher.click(item)
                onClose()
                
            },
            onHoverChange: onHover
        )
        
        if let fileTarget = item as? any FileAccepting {
            segment.dropDestination(for: URL.self) { urls, _ in
                guard dispatcher.drop(urls, on: fileTarget) else {
                    return false
                }
                
                onClose()
                return true
            } isTargeted: { targeted in
                onHover(targeted)
            }
        } else {
            segment
        }
    }
}

#Preview("Radial menu") {
    RadialMenuView(
        items: RedactionModule().items,
        onClose: {}
    )
    .padding(40)
    .background(Color(nsColor: .darkGray))
}
