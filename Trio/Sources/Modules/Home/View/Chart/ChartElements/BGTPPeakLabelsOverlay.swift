import Charts
import Foundation
import SwiftUI

/// Read-only overlay adapted from Tai's peak labels for BGTP's diamond marks.
/// Coordinates are plot-relative; this never participates in chart scales.
struct BGTPPeakLabelsOverlay: View {
    let proxy: ChartProxy
    let peaks: [(date: Date, glucose: Int16, type: BGTPPeakType)]
    let glucose: [GlucoseStored]
    let carbs: [CarbEntryStored]
    let insulinMarks: InsulinView
    let units: GlucoseUnits
    let glucoseColorScheme: GlucoseColorScheme
    let highGlucose: Decimal
    let lowGlucose: Decimal
    let target: Decimal

    private struct Placed {
        let point: CGPoint
        let rect: CGRect
        let text: String
        let color: Color
    }

    var body: some View {
        GeometryReader { geo in
            if let anchor = proxy.plotFrame {
                let frame = geo[anchor]
                let placed = placements(size: frame.size)
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(placed.indices, id: \.self) { index in
                        let label = placed[index]
                        Path { path in
                            path.move(to: label.point)
                            let edge = label.rect.midY < label.point.y ? label.rect.maxY : label.rect.minY
                            path.addLine(to: CGPoint(x: label.rect.midX, y: edge))
                        }
                        .stroke(BlackGoldChrome.champagne.opacity(0.7), lineWidth: 0.65)
                        Text(label.text)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(label.color)
                            .lineLimit(1)
                            .frame(width: label.rect.width, height: label.rect.height)
                            .background {
                                ZStack {
                                    BGTPPeakBadgeShape()
                                        .fill(LinearGradient(
                                            colors: [Color(white: 0.10), BlackGoldChrome.charcoal, .black],
                                            startPoint: .topLeading, endPoint: .bottomTrailing
                                        ))
                                    BGTPPeakBadgeGrain()
                                        .stroke(Color.white.opacity(0.055), lineWidth: 0.35)
                                        .clipShape(BGTPPeakBadgeShape())
                                }
                            }
                            .overlay {
                                ZStack {
                                    BGTPPeakBadgeShape(edgeInset: 0.4)
                                        .stroke(LinearGradient(
                                            colors: [BlackGoldChrome.highlight, BlackGoldChrome.bronze, BlackGoldChrome.champagne],
                                            startPoint: .topLeading, endPoint: .bottomTrailing
                                        ), lineWidth: 0.8)
                                    BGTPPeakBadgeShape(edgeInset: 1.5)
                                        .stroke(BlackGoldChrome.champagne.opacity(0.30), lineWidth: 0.35)
                                }
                            }
                            .position(x: label.rect.midX, y: label.rect.midY)
                    }
                }
                .frame(width: frame.width, height: frame.height)
                .clipped()
                .offset(x: frame.minX, y: frame.minY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func displayValue(_ bg: Int16) -> Decimal {
        units == .mgdL ? Decimal(bg) : Decimal(bg).asMmolL
    }

    private func point(date: Date, value: Decimal) -> CGPoint? {
        guard let x = proxy.position(forX: date), let y = proxy.position(forY: value),
              x.isFinite, y.isFinite else { return nil }
        return CGPoint(x: x, y: y)
    }

    private func obstacles() -> [CGRect] {
        var result = insulinMarks.peakLabelObstacles(proxy: proxy)
        for reading in glucose {
            guard let date = reading.date, let p = point(date: date, value: displayValue(reading.glucose)) else { continue }
            let radius: CGFloat = reading.isManual ? 8 : 4
            result.append(CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
            if let smoothed = reading.smoothedGlucose, smoothed != 0 {
                let value = units == .mgdL ? smoothed.decimalValue : smoothed.decimalValue.asMmolL
                if let p = point(date: date, value: value) {
                    result.append(CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6))
                }
            }
        }
        for carb in carbs {
            guard let date = carb.date,
                  let bg = MainChartHelper.timeToNearestGlucose(glucoseValues: glucose, time: date.timeIntervalSince1970)?.glucose,
                  let p = point(date: date, value: displayValue(bg) - MainChartHelper.bolusOffset(units: units))
            else { continue }
            let size = min(MainChartHelper.Config.carbsSize + CGFloat(carb.carbs) * MainChartHelper.Config.carbsScale,
                           MainChartHelper.Config.maxCarbSize)
            let width = max(size + 6, CGFloat(String(describing: carb.carbs).count) * 7 + 8)
            result.append(CGRect(x: p.x - width / 2, y: p.y - size / 2 - 2, width: width, height: size + 22))
        }
        return result
    }

    private func placements(size: CGSize) -> [Placed] {
        guard size.width > 40, size.height > 36 else { return [] }
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
        var occupied = obstacles()
        var placed: [Placed] = []
        for peak in peaks.sorted(by: { $0.date < $1.date }) {
            guard let p = point(date: peak.date, value: displayValue(peak.glucose)), bounds.contains(p) else { continue }
            let text = Decimal(peak.glucose).formatted(for: units)
            let width = max(CGFloat(30), CGFloat(text.count) * 7 + 10)
            let height: CGFloat = 18
            let nearby = occupied.filter { $0.maxX >= p.x - 90 && $0.minX <= p.x + 90 }
            let sign: CGFloat = peak.type == .min ? 1 : -1
            guard let rect = BGTPPeakLabelPlacement.place(
                point: p, size: CGSize(width: width, height: height),
                preferredSide: sign, bounds: bounds, obstacles: nearby
            ) else { continue }
            let color = glucoseColorScheme == .dynamicColor
                ? DarkFirePalette.glucose(Double(peak.glucose))
                : Trio.getDynamicGlucoseColor(glucoseValue: Decimal(peak.glucose), highGlucoseColorValue: highGlucose,
                                              lowGlucoseColorValue: lowGlucose, targetGlucose: target,
                                              glucoseColorScheme: glucoseColorScheme)
            occupied.append(rect.insetBy(dx: -3, dy: -3))
            placed.append(Placed(point: p, rect: rect, text: text, color: color))
        }
        return placed
    }
}

/// Miniature BGTP rail: four 45-degree chamfers, with an inset double gold rim.
/// The original badge frame stays intact for collision placement.
private struct BGTPPeakBadgeShape: Shape {
    var edgeInset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: edgeInset, dy: edgeInset)
        let cut = min(CGFloat(3.6), min(r.width, r.height) / 4)
        var path = Path()
        path.move(to: CGPoint(x: r.minX + cut, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX - cut, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY + cut))
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - cut))
        path.addLine(to: CGPoint(x: r.maxX - cut, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX + cut, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX, y: r.maxY - cut))
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + cut))
        path.closeSubpath()
        return path
    }
}

/// Fine, low-contrast metal brushing; clipped to the badge, never across CGM.
private struct BGTPPeakBadgeGrain: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        var y = rect.minY + 1
        while y < rect.maxY {
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y + 0.6))
            y += 2
        }
        return path
    }
}
