import SwiftUI

struct CenterButton: View {
    let diameter: CGFloat
    let onTap: () -> Void

    @State private var isHovered = false

    private typealias Tokens = RadialTokens
    private typealias Colors = RadialColors

    var body: some View {
        Button(action: onTap) {
            ZStack {
                Circle()
                    .fill(isHovered ? Colors.centerHover : Colors.centerFace)
                    .frame(width: diameter, height: diameter)
                    .overlay {
                        Circle()
                            .stroke(Colors.border, lineWidth: Tokens.ringBorderWidth)
                    }

                Image(systemName: "xmark")
                    .font(.system(size: Tokens.closeIconSize, weight: .bold))
                    .foregroundStyle(isHovered ? Colors.centerIconHover : Colors.iconDefault)
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .animation(Tokens.hoverAnimation, value: isHovered)
        .contentShape(Circle())
    }
}
