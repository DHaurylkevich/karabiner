import SwiftUI

struct DonutSegment: Shape {
    var startAngle: Angle
    var endAngle: Angle
    var innerRadiusRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * innerRadiusRatio

        guard outer > 0, inner > 0 else {
            return Path()
        }

        let start = startAngle.degrees
        let end = endAngle.degrees
        let endRadians = end * .pi / 180

        var path = Path()

        path.move(to: CGPoint(x: center.x + outer * cos(start * .pi / 180), y: center.y + outer * sin(start * .pi / 180)))

        path.addArc(
            center: center,
            radius: outer,
            startAngle: .degrees(start),
            endAngle: .degrees(end),
            clockwise: false
        )

        path.addLine(
            to: CGPoint(
                x: center.x + inner * cos(endRadians),
                y: center.y + inner * sin(endRadians)
            )
        )

        path.addArc(
            center: center,
            radius: inner,
            startAngle: .degrees(end),
            endAngle: .degrees(start),
            clockwise: true
        )

        path.closeSubpath()

        return path
    }
}
