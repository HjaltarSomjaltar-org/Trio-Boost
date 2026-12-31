import CoreGraphics

/// Fixed zone heights for the non-scrolling Home dashboard; the chart takes the remainder.
enum HomeLayout {
    /// header slot: pump panel / glucose bobble / loop status; includes room
    /// for the sensor arc/tag overhanging the bobble
    static let headerHeight: CGFloat = 120
    /// Visible instrument height shared by both metric rows, adjustments and TIR.
    static let instrumentRowHeight: CGFloat = 42
    static let instrumentRowInset: CGFloat = 10
    static let metricRowVerticalInset: CGFloat = 3
    /// Each metric row includes its own vertical breathing room.
    static var mealSlotHeight: CGFloat { instrumentRowHeight + 2 * metricRowVerticalInset }
    static var therapyRowsHeight: CGFloat { mealSlotHeight }
    /// One shared geometry for the right-side progress rail, the graph mask, and NOW.
    static let bolusRailGap: CGFloat = 5
    static func bolusRailWidth(for plotWidth: CGFloat) -> CGFloat {
        min(92, max(72, plotWidth * 0.26))
    }

    /// Keep the dotted line just inside the chart mask so it remains visible
    /// when the progress rail covers the predictions. No domain/zoom change.
    static func followForecastSeconds(visibleSeconds: Double, fullWidth: CGFloat, axisGutter: CGFloat) -> Double {
        let plotWidth = max(fullWidth - axisGutter, 1)
        let coveredWidth = bolusRailWidth(for: fullWidth) + bolusRailGap + 1
        let fraction = min(max(coveredWidth / plotWidth, 0.10), 0.85)
        return visibleSeconds * Double(fraction)
    }

    /// Adjustment panel slot; bolus progress lives in the chart rail.
    static let bottomPanelHeight = instrumentRowHeight
    /// Stats banner slot below the adjustment panel.
    static let statsBannerHeight = instrumentRowHeight
    /// clear air above, between, and below the bottom-zone panels
    static let bottomZonePadding: CGFloat = 7
    static var bottomZoneHeight: CGFloat { bottomPanelHeight + statsBannerHeight + 3 * bottomZonePadding }
    /// pull distance that triggers the forced loop
    static let refreshTriggerDistance: CGFloat = 70
    /// indicator row height while the loop runs
    static let refreshIndicatorHeight: CGFloat = 40
    /// last-resort chart floor; must stay below the tightest natural allocation
    /// (SE under the iOS 26 tab bar + accessory leaves ~140) or the bottom zone overflows
    static let chartMinHeight: CGFloat = 130
}

