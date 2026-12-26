import SwiftUI

struct LiquidFireOrganicBorder: Shape {
    var radius: CGFloat = 18
    var phase: Double = 0

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let outer = rect.insetBy(dx: 1, dy: 1)
        let t = phase * 0.35

        let left = CGFloat(2.15 + 0.65 * sin(t))
        let right = CGFloat(2.15 + 0.65 * cos(t * 0.8))
        let top = CGFloat(2.15 + 0.55 * sin(t + 1.4))
        let bottom = CGFloat(2.15 + 0.55 * cos(t + 2.1))

        let inner = CGRect(
            x: outer.minX + left,
            y: outer.minY + top,
            width: max(0, outer.width - left - right),
            height: max(0, outer.height - top - bottom)
        )

        var path = LiquidFireOrganicShape(
            radius: radius
        ).path(in: outer)

        path.addPath(
            LiquidFireOrganicShape(
                radius: max(2, radius - 2)
            ).path(in: inner)
        )

        return path
    }
}
