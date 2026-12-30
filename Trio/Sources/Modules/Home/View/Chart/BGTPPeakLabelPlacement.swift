import Foundation

/// A bounded candidate search on the preferred side of the peak, then the
/// opposite side. Never falls back to overlapping labels or the plot gutter.
enum BGTPPeakLabelPlacement {
    static func place(point: CGPoint, size: CGSize, preferredSide: CGFloat, bounds: CGRect, obstacles: [CGRect]) -> CGRect? {
        for side in [preferredSide, -preferredSide] {
            for dy in [CGFloat(18), 30, 42, 54, 66] {
                for dx in [CGFloat(0), -13, 13, -26, 26, -39, 39, -52, 52] {
                    let rect = CGRect(x: point.x + dx - size.width / 2,
                                      y: point.y + side * dy - size.height / 2,
                                      width: size.width, height: size.height)
                    if bounds.contains(rect), !obstacles.contains(where: { $0.intersects(rect) }) {
                        return rect
                    }
                }
            }
        }
        return nil
    }
}
