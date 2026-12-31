//
//  LiveActivityChartView.swift
//  Trio
//
//  Created by Cengiz Deniz on 17.10.24.
//
import Charts
import Foundation
import SwiftUI
import WidgetKit

private enum ForecastDisplayTypeKey {
    static let lines = "lines"
    static let cone = "cone"
}

struct LiveActivityChartView: View {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.isWatchOS) var isWatchOS

    var context: ActivityViewContext<LiveActivityAttributes>
    var additionalState: LiveActivityAttributes.ContentAdditionalState
    var showPeakLabels = false

    var body: some View {
        let state = context.state
        let isMgdL: Bool = state.unit == "mg/dL"

        let maxThreshhold: Decimal = isWatchOS ? 220 : 300

        // Determine scale, accounting for both glucose history and prediction values
        let chartMin = additionalState.chart.min(by: { $0.value < $1.value })?.value ?? 39
        let chartMax = additionalState.chart.max(by: { $0.value < $1.value })?.value ?? maxThreshhold
        let forecastMin = additionalState.minForecast.min().map { Decimal($0) } ?? chartMin
        let forecastMax = min(additionalState.maxForecast.max().map { Decimal($0) } ?? chartMax, maxThreshhold)
        let minValue = min(min(chartMin, forecastMin), 39)
        let maxValue = max(max(chartMax, forecastMax), maxThreshhold)

        let yAxisRuleMarkMin = isMgdL ? state.lowGlucose : state.lowGlucose
            .asMmolL
        let yAxisRuleMarkMax = isMgdL ? state.highGlucose : state.highGlucose
            .asMmolL
        let target = isMgdL ? state.target : state.target.asMmolL

        let isOverrideActive = additionalState.isOverrideActive == true
        let isTempTargetActive = additionalState.isTempTargetActive == true
        let hasForecast = !additionalState.minForecast.isEmpty || !additionalState.forecastLines.isEmpty

        let calendar = Calendar.current
        let now = Date()

        let startDate = calendar.date(byAdding: .hour, value: isWatchOS ? -3 : -6, to: now) ?? now
        let endDate: Date = {
            let baseEnd = calendar.date(byAdding: .minute, value: isWatchOS ? 5 : 0, to: now) ?? now
            guard hasForecast, let anchorDate = state.date else { return baseEnd }
            let forecastCount = max(
                additionalState.minForecast.count,
                additionalState.forecastLines.max(by: { $0.values.count < $1.values.count })?.values.count ?? 0
            )
            let predictionEnd = anchorDate.addingTimeInterval(TimeInterval(forecastCount * 300))
            return max(baseEnd, predictionEnd)
        }()

        // Match the fixed limit guides in the main chart, independently of BG colors.
        let highColor = Color(red: 0.96, green: 0.72, blue: 0.25)
        let lowColor = Color(red: 1.0, green: 0.37, blue: 0.32)

        Chart {
            if !isWatchOS {
                RectangleMark(
                    xStart: .value("Start", startDate), xEnd: .value("End", endDate),
                    yStart: .value("Low", yAxisRuleMarkMin), yEnd: .value("High", yAxisRuleMarkMax)
                )
                .foregroundStyle(Color.green.opacity(0.10))
                .accessibilityHidden(true)
            }
            RuleMark(y: .value("High", yAxisRuleMarkMax))
                .foregroundStyle(highColor)
                .lineStyle(.init(lineWidth: 1, dash: [5]))

            RuleMark(y: .value("Low", yAxisRuleMarkMin))
                .foregroundStyle(lowColor)
                .lineStyle(.init(lineWidth: 1, dash: [5]))

            RuleMark(y: .value("Target", target))
                .foregroundStyle(.green.gradient)
                .lineStyle(.init(lineWidth: 1.5))

            if isOverrideActive {
                drawActiveOverrides()
            }

            if isTempTargetActive {
                drawActiveTempTarget()
            }

            if hasForecast, let anchorDate = state.date {
                if additionalState.forecastDisplayType == ForecastDisplayTypeKey.lines {
                    drawForecastLines(anchorDate: anchorDate, isMgdL: isMgdL)
                } else {
                    drawForecastCone(anchorDate: anchorDate, isMgdL: isMgdL, maxValue: maxValue)
                }
            }

            drawChart(yAxisRuleMarkMin: yAxisRuleMarkMin, yAxisRuleMarkMax: yAxisRuleMarkMax)
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine(stroke: .init(lineWidth: 0.65, dash: [2, 3]))
                    .foregroundStyle(Color.white.opacity(colorScheme == .light ? 1 : 0.5))
                AxisValueLabel().foregroundStyle((context.state.decorativeTheme ?? .blackGold).neutral()).font(.system(size: 10))
            }
        }
        .chartYScale(domain: state.unit == "mg/dL" ? minValue ... maxValue : minValue.asMmolL ... maxValue.asMmolL)
        .chartYAxis(isWatchOS ? .hidden : .visible)
        .chartPlotStyle { plotContent in
            plotContent
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(colorScheme == .light ? Color.black.opacity(0.2) : .clear)
                )
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .chartXScale(domain: startDate ... endDate)
        .chartOverlay { proxy in
            if showPeakLabels && !isWatchOS {
                GeometryReader { geometry in
                    if let frame = proxy.plotFrame {
                        let bounds = geometry[frame]
                        peakLabels(proxy: proxy, bounds: bounds, start: startDate, end: endDate, isMgdL: isMgdL)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .chartXAxis {
            AxisMarks(position: .automatic, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: .init(lineWidth: 0.65, dash: [2, 3]))
                    .foregroundStyle(Color.primary.opacity(colorScheme == .light ? 1 : 0.5))
                if !isWatchOS {
                    AxisValueLabel(format: .dateTime.hour()).font(.system(size: 10))
                }
            }
        }
    }

    // Historical extrema only; use the same ±2 hour window and gap guard as Home.
    // The overlay never contributes to chart scale or forecast data.
    private struct PeakBadge: Identifiable {
        let id: Date
        let point: CGPoint
        let rect: CGRect
        let label: String
        let color: Color
    }

    private func peakLabels(proxy: ChartProxy, bounds: CGRect, start: Date, end: Date, isMgdL: Bool) -> some View {
        let points = additionalState.chart.filter { $0.value > 0 && $0.date >= start && $0.date <= end }
            .sorted { $0.date < $1.date }
        var badges: [PeakBadge] = []
        if points.count >= 3, bounds.width > 40, bounds.height > 20 {
            let anchors: [CGPoint] = points.compactMap { item in
                guard let x = proxy.position(forX: item.date),
                      let y = proxy.position(forY: isMgdL ? item.value : item.value.asMmolL)
                else { return nil }
                return CGPoint(x: bounds.minX + x, y: bounds.minY + y)
            }
            for index in 1..<(points.count - 1) {
                let item = points[index]
                guard item.date.timeIntervalSince(points[index - 1].date) <= 900,
                      points[index + 1].date.timeIntervalSince(item.date) <= 900 else { continue }
                let nearby = points.filter { abs($0.date.timeIntervalSince(item.date)) <= 7200 }
                guard let highest = nearby.map(\.value).max(),
                      let lowest = nearby.map(\.value).min(), highest > lowest else { continue }
                let isMax = item.value == highest
                guard isMax || item.value == lowest,
                      nearby.last(where: { $0.value == item.value })?.date == item.date,
                      let x = proxy.position(forX: item.date),
                      let y = proxy.position(forY: isMgdL ? item.value : item.value.asMmolL) else { continue }
                let point = CGPoint(x: bounds.minX + x, y: bounds.minY + y)
                guard bounds.contains(point) else { continue }
                let label = (isMgdL ? item.value : item.value.asMmolL)
                    .formatted(.number.precision(.fractionLength(isMgdL ? 0 : 1)))
                let width = max(CGFloat(label.count) * 5 + 9, 24)
                let height: CGFloat = 14
                let color = context.state.glucoseColorScheme == "staticColor"
                    ? Color.getDynamicGlucoseColor(glucoseValue: item.value,
                        highGlucoseColorValue: context.state.highGlucose,
                        lowGlucoseColorValue: context.state.lowGlucose,
                        targetGlucose: context.state.target,
                        glucoseColorScheme: context.state.glucoseColorScheme)
                    : Color.redObsidianGlucose(item.value)
                let centerX = min(max(point.x, bounds.minX + width / 2 + 1), bounds.maxX - width / 2 - 1)
                let offsets: [CGFloat] = isMax ? [-13, 13, -22, 22] : [13, -13, 22, -22]
                for offset in offsets {
                    let rect = CGRect(x: centerX - width / 2, y: point.y + offset - height / 2, width: width, height: height)
                    guard bounds.insetBy(dx: 1, dy: 1).contains(rect),
                          !badges.contains(where: { $0.rect.insetBy(dx: -3, dy: -2).intersects(rect) }),
                          !anchors.contains(where: { rect.insetBy(dx: -2, dy: -2).contains($0) }) else { continue }
                    badges.append(PeakBadge(id: item.date, point: point, rect: rect, label: label, color: color))
                    break
                }
                if badges.count >= 4 { break }
            }
        }
        let gold = (context.state.decorativeTheme ?? .blackGold).metal(0.87, 0.69, 0.36)
        return ZStack {
            ForEach(badges) { badge in
                Path { path in
                    path.move(to: badge.point)
                    path.addLine(to: CGPoint(x: badge.rect.midX,
                                             y: badge.rect.midY < badge.point.y ? badge.rect.maxY : badge.rect.minY))
                }
                .stroke(gold.opacity(0.75), lineWidth: 0.6)
                Text(badge.label)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(badge.color)
                    .frame(width: badge.rect.width, height: badge.rect.height)
                    .background { PeakBadgeBezel().fill(Color.black) }
                    .overlay { PeakBadgeBezel().stroke(gold, lineWidth: 0.8) }
                    .position(x: badge.rect.midX, y: badge.rect.midY)
            }
        }
    }

    private struct PeakBadgeBezel: Shape {
        func path(in rect: CGRect) -> Path {
            let cut: CGFloat = 3
            return Path { p in
                p.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cut))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut))
                p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cut))
                p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
                p.closeSubpath()
            }
        }
    }

    private func drawActiveOverrides() -> some ChartContent {
        let start: Date = context.state.detailedViewState.overrideDate

        let duration = context.state.detailedViewState.overrideDuration
        let durationAsTimeInterval = TimeInterval((duration as NSDecimalNumber).doubleValue * 60) // return seconds

        let end: Date = duration == 0
            ? Date(timeIntervalSinceNow: 7200)
            : start.addingTimeInterval(durationAsTimeInterval)
        let target = context.state.detailedViewState.overrideTarget

        return RuleMark(
            xStart: .value("Start", start, unit: .second),
            xEnd: .value("End", end, unit: .second),
            y: .value("Value", target)
        )
        .foregroundStyle(Color.purple.opacity(0.6))
        .lineStyle(.init(lineWidth: 8))
    }

    private func drawActiveTempTarget() -> some ChartContent {
        let start: Date = context.state.detailedViewState.tempTargetDate

        let duration = context.state.detailedViewState.tempTargetDuration
        let durationAsTimeInterval = TimeInterval((duration as NSDecimalNumber).doubleValue * 60) // return seconds

        let end: Date = start.addingTimeInterval(durationAsTimeInterval)
        let target = context.state.detailedViewState.tempTargetTarget

        return RuleMark(
            xStart: .value("Start", start, unit: .second),
            xEnd: .value("End", end, unit: .second),
            y: .value("Value", target)
        )
        .foregroundStyle(Color("LoopGreen").opacity(0.6))
        .lineStyle(.init(lineWidth: 8))
    }

    private func timeForIndex(_ index: Int, anchorDate: Date) -> Date {
        anchorDate.addingTimeInterval(TimeInterval(index * 300))
    }

    private func drawForecastCone(anchorDate: Date, isMgdL: Bool, maxValue: Decimal) -> some ChartContent {
        let minForecast = additionalState.minForecast
        let maxForecast = additionalState.maxForecast
        let cappedMax = isMgdL ? maxValue : maxValue.asMmolL
        let count = min(minForecast.count, maxForecast.count)

        // Pre-compute cone data to avoid conditionals inside the ForEach closure
        let coneData: [(date: Date, yMin: Decimal, yMax: Decimal)] = (0 ..< count).map { index in
            let xValue = timeForIndex(index, anchorDate: anchorDate)
            let delta = minForecast[index] - maxForecast[index]
            let yMin: Decimal
            let yMax: Decimal
            if delta == 0 {
                let base = isMgdL ? Decimal(minForecast[index]) : Decimal(minForecast[index]).asMmolL
                yMin = base - 1
                yMax = base + 1
            } else {
                yMin = isMgdL ? Decimal(minForecast[index]) : Decimal(minForecast[index]).asMmolL
                yMax = isMgdL ? Decimal(maxForecast[index]) : Decimal(maxForecast[index]).asMmolL
            }
            return (date: xValue, yMin: min(yMin, cappedMax), yMax: min(yMax, cappedMax))
        }

        return ForEach(coneData.indices, id: \.self) { i in
            AreaMark(
                x: .value("Time", coneData[i].date),
                yStart: .value("Min", coneData[i].yMin),
                yEnd: .value("Max", coneData[i].yMax)
            )
            .foregroundStyle(Color.blue.opacity(0.5))
            .interpolationMethod(.linear)
        }
    }

    private func drawForecastLines(anchorDate: Date, isMgdL: Bool) -> some ChartContent {
        let colorMap: [String: Color] = [
            "iob": Color(red: 0.118, green: 0.588, blue: 0.988),
            "cob": Color.orange,
            "uam": Color(red: 0.820, green: 0.169, blue: 0.969),
            "zt": Color(red: 0.443, green: 0.380, blue: 0.937)
        ]

        let points: [(series: String, date: Date, value: Decimal)] = additionalState.forecastLines.flatMap { line in
            line.values.enumerated().map { index, value in
                let displayValue = isMgdL ? Decimal(value) : Decimal(value).asMmolL
                return (series: line.type, date: timeForIndex(index, anchorDate: anchorDate), value: displayValue)
            }
        }

        return ForEach(0 ..< points.count, id: \.self) { i in
            let point = points[i]
            LineMark(
                x: .value("Time", point.date),
                y: .value("Value", point.value),
                series: .value("Type", point.series)
            )
            .foregroundStyle(colorMap[point.series] ?? Color.gray)
            .lineStyle(.init(lineWidth: 1.5))
            .interpolationMethod(.linear)
        }
    }

    private func drawChart(yAxisRuleMarkMin _: Decimal, yAxisRuleMarkMax _: Decimal) -> some ChartContent {
        let hasStaticColorScheme = context.state.glucoseColorScheme == "staticColor"
        let isMgdL = context.state.unit == "mg/dL"

        let threeHours = TimeInterval(10800)
        let chartData = isWatchOS ? additionalState.chart
            .filter { abs($0.date.timeIntervalSinceNow) < threeHours } : additionalState
            .chart

        return ForEach(chartData, id: \.self) { item in
            let displayValue = isMgdL ? item.value : item.value.asMmolL

            let pointMarkColor = hasStaticColorScheme
                ? Color.getDynamicGlucoseColor(
                    glucoseValue: item.value,
                    highGlucoseColorValue: context.state.highGlucose,
                    lowGlucoseColorValue: context.state.lowGlucose,
                    targetGlucose: context.state.target,
                    glucoseColorScheme: context.state.glucoseColorScheme
                )
                : Color.redObsidianGlucose(item.value)

            let pointMark = PointMark(
                x: .value("Time", item.date),
                y: .value("Value", displayValue)
            )
            .symbolSize(9)
            .shadow(color: Color.black.opacity(0.15), radius: 0.5, x: 0, y: 0)

            pointMark.foregroundStyle(pointMarkColor)
        }
    }
}
