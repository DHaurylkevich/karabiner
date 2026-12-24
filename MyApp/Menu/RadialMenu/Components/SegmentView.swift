import SwiftUI

struct SegmentView: View {
    let item: any MenuItem
    let index: Int
    let totalCount: Int
    let outerRadius: CGFloat
    let innerRadiusRatio: CGFloat
    let isHovered: Bool

    let onTap: () -> Void
    let onHoverChange: (Bool) -> Void
    
    private typealias Tokens = RadialTokens
    
    private var segmentAngle: Double { 360.0 / Double(totalCount) }
    private var startAngle: Double { Double(index) * segmentAngle - 90 }
    private var endAngle: Double { startAngle + segmentAngle }
    private var middleAngle: Double { (startAngle + endAngle) / 2 }
    private var middleRadius: CGFloat { outerRadius * (1 + innerRadiusRatio) / 2 }

    private var segmentShape: DonutSegment {
        DonutSegment(
            startAngle: .degrees(startAngle),
            endAngle: .degrees(endAngle),
            innerRadiusRatio: innerRadiusRatio
        )
    }

    var body: some View {
        Button(action: onTap) {
            Image(systemName: item.icon)
                .font(.system(size: Tokens.iconSize, weight: .bold))
                .scaleEffect(isHovered ? 1.05 : 1)
        }
        .buttonStyle(
            SegmentButtonStyle(
                segmentShape: segmentShape,
                middleAngle: middleAngle,
                middleRadius: middleRadius,
                isHovered: isHovered
            )
        )
        .onHover(perform: onHoverChange)
        .contentShape(segmentShape)
    }
}

private struct SegmentButtonStyle: ButtonStyle {
    let segmentShape: DonutSegment
    let middleAngle: Double
    let middleRadius: CGFloat
    let isHovered: Bool

    private typealias Tokens = RadialTokens
    private typealias Colors = RadialColors

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed

        ZStack {
            segmentShape
                .fill(isHovered ? Colors.segmentHover : Colors.segmentFace)

            segmentShape
                .stroke(
                    Colors.border,
                    style: StrokeStyle(
                        lineWidth: Tokens.borderWidth,
                        lineJoin: .miter
                    )
                )

            configuration.label
                .foregroundStyle(isHovered ? Colors.iconHover : Colors.iconDefault)
                .scaleEffect(isPressed ? 0.86 : 1)
                .offset(
                    x: middleRadius * cos(middleAngle * .pi / 180),
                    y: middleRadius * sin(middleAngle * .pi / 180)
                )
        }
        .animation(Tokens.hoverAnimation, value: isHovered)
        .animation(Tokens.hoverAnimation, value: isPressed)
    }
}
