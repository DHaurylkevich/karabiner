import SwiftUI

enum RadialTokens {
    static let outerRadius: CGFloat = 104
    static let innerHoleRatio: CGFloat = 0.37

    static let menuPadding: CGFloat = 8
    static let menuDiameter: CGFloat = outerRadius * 2 + menuPadding * 2
    static let centerButtonDiameter: CGFloat = outerRadius * innerHoleRatio * 2

    static let shadowMargin: CGFloat = 28
    static let labelStripHeight: CGFloat = 26
    static let spacing: CGFloat = 12

    static let panelWidth: CGFloat = menuDiameter + shadowMargin * 2
    static let panelHeight: CGFloat = shadowMargin * 2 + menuDiameter + spacing + labelStripHeight

    static let ringCenterOffsetFromBottom: CGFloat =
        shadowMargin + labelStripHeight + spacing + menuDiameter / 2

    static let screenEdgeMargin: CGFloat = 10
    static let iconSize: CGFloat = 21
    static let closeIconSize: CGFloat = 13

    static let borderWidth: CGFloat = 1
    static let ringBorderWidth: CGFloat = 2

    static let hoverAnimation: Animation = .easeOut(duration: 0.08)
    static let appearAnimation: Animation = .easeOut(duration: 0.12)
    static let appearScale: CGFloat = 0.90
    static let appearDuration: TimeInterval = 0.12
    static let dismissDuration: TimeInterval = 0.08
}

enum RadialColors {
    static let face = Color.white
    static let border = Color.black
    static let muted = Color.black.opacity(0.25)

    static let segmentFace = Color.white
    static let segmentHover = Color.black.opacity(0.12)
    static let iconDefault = Color.black
    static let iconHover = Color.accentColor

    static let centerFace = Color.white
    static let centerHover = Color.black.opacity(0.12)
    static let centerIconHover = Color.accentColor

    static let tooltipText = Color.black
}
