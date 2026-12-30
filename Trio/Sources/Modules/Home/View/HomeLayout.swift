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

