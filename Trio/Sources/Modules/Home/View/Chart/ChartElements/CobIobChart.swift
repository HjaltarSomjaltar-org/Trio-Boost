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

    /// A single, plot-aligned horizontal gradient is shared by the entire
    /// AreaMark series. Each sample contributes the same V5 color as its
    /// point, so the fill under higher IOB is darker blue, independent of
    /// the chart's current vertical scale or scroll position.
    private func precisionIobAreaGradient(
        _ samples: [(date: Date, value: Double)],
        projected: Bool
    ) -> LinearGradient {
        let duration = max(windowEnd.timeIntervalSince(windowStart), 1)
        let ordered = samples.filter { $0.value.isFinite }.sorted { $0.date < $1.date }
        var stops: [Gradient.Stop] = ordered.map { sample in
            let location = min(1, max(0, sample.date.timeIntervalSince(windowStart) / duration))
            let strength = min(1, abs(sample.value) / 9.6)
            let opacity = projected ? 0.10 + 0.14 * strength : 0.24 + 0.25 * strength
            return Gradient.Stop(color: DarkFirePalette.iob(sample.value).opacity(opacity),
                                 location: CGFloat(location))
        }
        guard let first = stops.first, let last = stops.last else {
            let neutral = Color.insulin.opacity(projected ? 0.1 : 0.2)
            return LinearGradient(colors: [neutral, neutral], startPoint: .leading, endPoint: .trailing)
        }
        if first.location > 0 {
            stops.insert(Gradient.Stop(color: first.color, location: 0), at: 0)
        }
        if last.location < 1 {
            stops.append(Gradient.Stop(color: last.color, location: 1))
        }
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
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

        let samples: [(date: Date, value: Double)] = filteredDeterminations.compactMap { item in
            guard let date = item.deliverAt, let value = item.iob?.doubleValue else { return nil }
            return (date: date, value: value)
        }
        let fill = precisionIobAreaGradient(samples, projected: false)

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

        let fill = precisionIobAreaGradient(points.map { (date: $0.date, value: $0.value) }, projected: true)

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
