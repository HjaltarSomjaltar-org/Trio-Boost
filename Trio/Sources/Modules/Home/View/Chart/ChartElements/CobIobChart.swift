import Charts
import Foundation
import SwiftUI

extension MainChartCanvas {
    var cobIobChart: some View {
        Chart {
            drawCurrentTimeMarker()
            drawIOBChart()
            drawIobProjection()
        }
        .chartLegend(.hidden)
        .frame(width: canvasWidth, height: cobIobHeight)
        .chartXScale(domain: windowStart ... windowEnd)
        .chartXAxis { basalChartXAxis }
        .chartYAxis(.hidden)
        .chartYScale(domain: combinedYDomain())
        // report the pane's true plot rect: the hour labels reserve space inside
        // the pane frame, so the plot is shorter than cobIobHeight. The overlay
        // (chart-sized, NOT plot-sized) resolves the plot anchor and rebases it
        // into canvas coordinates for the shell's selection dots.
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let plotAnchor = proxy.plotFrame {
                    let chartFrame = geo.frame(in: .named(MainChartCanvas.coordinateSpaceName))
                    let plotLocal = geo[plotAnchor]
                    Color.clear.preference(
                        key: CobIobPlotFrameKey.self,
                        value: plotLocal.offsetBy(dx: chartFrame.minX, dy: chartFrame.minY)
                    )
                }
            }
        }
    }

    func combinedYDomain() -> ClosedRange<Double> {
        precisionIobDomain(state: state)
    }

    /// One value-aligned vertical gradient for the entire pane. Every pixel
    /// at the same IOB level has the same color regardless of time or zoom.
    /// These are fill-only stops: the existing points and line are unchanged.
    private func precisionIobAreaGradient(projected: Bool) -> LinearGradient {
        precisionInsulinAreaGradient(domain: combinedYDomain(), darkestAt: 5, opacity: projected ? 0.22 : 1)
    }

    /// Shared fill-only palette. The darkest blue is anchored to an actual
    /// insulin value, not to the current axis maximum or a particular mark.
    func precisionInsulinAreaGradient(domain: ClosedRange<Double>, darkestAt: Double, opacity: Double = 1) -> LinearGradient {
        typealias Stop = (value: Double, red: Double, green: Double, blue: Double, alpha: Double)
        let basePalette: [Stop] = [
            (-1.5, 0.95, 0.25, 0.27, 0.52),
            (-0.1, 0.99, 0.40, 0.42, 0.55),
            (0, 170.0 / 255, 224.0 / 255, 1, 0.78),
            (0.5, 108.0 / 255, 186.0 / 255, 245.0 / 255, 0.76),
            (1.25, 49.0 / 255, 121.0 / 255, 209.0 / 255, 0.82),
            (2.5, 22.0 / 255, 52.0 / 255, 126.0 / 255, 0.92),
            (3.75, 13.0 / 255, 27.0 / 255, 83.0 / 255, 0.95),
            (5, 7.0 / 255, 13.0 / 255, 49.0 / 255, 0.97)
        ]
        let palette: [Stop] = basePalette.map { stop in
            (stop.value > 0 ? stop.value * darkestAt / 5 : stop.value,
             stop.red, stop.green, stop.blue, stop.alpha)
        }
        let span = max(domain.upperBound - domain.lowerBound, 0.001)

        // Interpolate an endpoint when the actual axis does not happen to
        // include a palette stop. Clamp hue only, never the numerical axis.
        func fillColor(at value: Double) -> Color {
            let clamped = min(max(value, palette[0].value), palette[palette.count - 1].value)
            let upperIndex = palette.firstIndex { $0.value >= clamped } ?? palette.count - 1
            let low = palette[max(0, upperIndex - 1)]
            let high = palette[upperIndex]
            let t = high.value == low.value ? 0 : (clamped - low.value) / (high.value - low.value)
            let red = low.red + (high.red - low.red) * t
            let green = low.green + (high.green - low.green) * t
            let blue = low.blue + (high.blue - low.blue) * t
            let alpha = low.alpha + (high.alpha - low.alpha) * t
            return Color(red: red, green: green, blue: blue).opacity(alpha * opacity)
        }

        let values = [domain.lowerBound]
            + palette.map { $0.value }.filter { $0 > domain.lowerBound && $0 < domain.upperBound }
            + [domain.upperBound]
        let stops = values.map { value in
            Gradient.Stop(color: fillColor(at: value), location: CGFloat((value - domain.lowerBound) / span))
        }
        return LinearGradient(stops: stops, startPoint: .bottom, endPoint: .top)
    }

    func drawIOBChart() -> some ChartContent {
        // Filter out duplicate entries by `deliverAt`,
        // We sometimes get two determinations when editing carbs, one without the entry-to-be-edited and then another one after editing the entry.
        // We are fetching determinations in descending order, so the first one is the latter determination (with correct amounts), so keeping the first one encountered.
        var seenDates = Set<Date>()
        let filteredDeterminations = windowedDeterminations.filter { item in
            if let date = item.deliverAt {
                if seenDates.contains(date) {
                    // Already seen this date – filter it out.
                    return false
                } else {
                    seenDates.insert(date)
                    return true
                }
            }
            return true
        }

        let fill = precisionIobAreaGradient(projected: false)

        return ForEach(filteredDeterminations) { item in

            let date: Date = item.deliverAt ?? Date()
            if let amountIOB = item.iob?.doubleValue {
            AreaMark(
                x: .value("Time", date),
                y: .value("Amount", amountIOB),
                series: .value("Series", "IOB"),
                stacking: .unstacked
            )
            .foregroundStyle(fill)
            .alignsMarkStylesWithPlotArea()
            LineMark(x: .value("Time", date), y: .value("Amount", amountIOB), series: .value("Series", "IOB"))
                .foregroundStyle(Color.insulin)
            PointMark(x: .value("Time", date), y: .value("Amount", amountIOB))
                .foregroundStyle(DarkFirePalette.iob(amountIOB))
                .symbolSize(9)
            }
        }
    }

    // MARK: - Projected IOB decay (dashed, from latest determination into the future)

    /// stale projections (older than the newest determination) render nothing
    private var projectionAnchor: Date {
        state.enactedAndNonEnactedDeterminations.first?.deliverAt ?? state.timerDate
    }

    /// The projection files can be up to one cycle newer than the newest
    /// determination (they are written before determineBasal); prepending the
    /// determination's own value bridges the gap so the dashed curves connect
    /// to the end of the historical lines.
    private func bridged(_ points: [ProjectionPoint], anchor: Date, anchorValue: Double?) -> [ProjectionPoint] {
        guard let first = points.first, first.date > anchor, let anchorValue else { return points }
        return [ProjectionPoint(date: anchor, value: anchorValue)] + points
    }

    func drawIobProjection() -> some ChartContent {
        let anchor = projectionAnchor
        let points = bridged(
            state.iobProjection.filter { $0.date >= anchor && $0.date <= windowEnd },
            anchor: anchor,
            anchorValue: state.enactedAndNonEnactedDeterminations.first?.iob?.doubleValue
        )

        let fill = precisionIobAreaGradient(projected: true)

        return ForEach(points) { point in
            let amount = point.value

            AreaMark(
                x: .value("Time", point.date),
                y: .value("Amount", amount),
                series: .value("Series", "IOBProjection"),
                stacking: .unstacked
            )
            .foregroundStyle(fill)
            .alignsMarkStylesWithPlotArea()
            LineMark(
                x: .value("Time", point.date),
                y: .value("Amount", amount),
                series: .value("Series", "IOBProjection")
            )
            .foregroundStyle(Color.insulin.opacity(0.8))
            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }

}
