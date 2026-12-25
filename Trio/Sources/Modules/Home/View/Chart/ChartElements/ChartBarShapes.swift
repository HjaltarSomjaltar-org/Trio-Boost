import SwiftUI

struct DownArrowBarShape: Shape {
    var arrowHeight: CGFloat = MainChartHelper.Config.barArrowHeight

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let bodyMaxY = max(rect.minY, rect.maxY - arrowHeight)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: bodyMaxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: bodyMaxY))
        path.closeSubpath()
        return path
    }
}

struct UpArrowBarShape: Shape {
    var arrowHeight: CGFloat = MainChartHelper.Config.barArrowHeight

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let bodyMinY = min(rect.maxY, rect.minY + arrowHeight)
        path.move(to: CGPoint(x: rect.minX, y: bodyMinY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: bodyMinY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}


/// A titanium bolt head and narrow stem for actual automated SMB deliveries.
/// The full original dose-height is preserved, including the head. At farther
/// zoom levels the head shrinks with the existing chart marker width.
struct TitaniumSMBBoltShape: Shape {
    let stemWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        guard w > 0, h > 0 else { return Path() }
        let d = min(w, h)
        let cx = rect.midX
        let y = rect.minY
        let stemHalf = min(stemWidth * 0.32, d * 0.30)
        let shoulder = d * 0.25
        let headBottom = y + d
        var p = Path()
        p.move(to: CGPoint(x: cx - shoulder, y: y))
        p.addLine(to: CGPoint(x: cx + shoulder, y: y))
        p.addLine(to: CGPoint(x: cx + d * 0.50, y: y + d * 0.50))
        p.addLine(to: CGPoint(x: cx + shoulder, y: headBottom))
        p.addLine(to: CGPoint(x: cx + stemHalf, y: headBottom))
        p.addLine(to: CGPoint(x: cx + stemHalf, y: rect.maxY))
        p.addLine(to: CGPoint(x: cx - stemHalf, y: rect.maxY))
        p.addLine(to: CGPoint(x: cx - stemHalf, y: headBottom))
        p.addLine(to: CGPoint(x: cx - shoulder, y: headBottom))
        p.addLine(to: CGPoint(x: cx - d * 0.50, y: y + d * 0.50))
        p.closeSubpath()
        // The socket is only cut when large enough to remain legible.
        if d >= 3.2 {
            let socket = d * 0.30
            p.addRect(CGRect(x: cx - socket / 2, y: y + (d - socket) / 2,
                             width: socket, height: socket))
        }
        return p
    }
}
