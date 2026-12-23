import Charts
import Foundation
import SwiftUI

/// Renders BG peak labels with collision avoidance against bolus/carb bar marks and the
/// glucose curve. Bars stay anchored to the curve at a fixed pixel offset; labels move
/// to find a collision-free position via `LabelPlacement.placeLabelCenter`.
struct PeakLabelsOverlay: View {
    @Environment(\.colorScheme) private var colorScheme

    let proxy: ChartProxy
    let peaks: [(date: Date, glucose: Int16, type: ExtremumType)]
    let glucoseData: [GlucoseStored]
    let insulinData: [PumpEventStored]
    let carbData: [CarbEntryStored]
    let units: GlucoseUnits
    let highGlucose: Decimal
    let lowGlucose: Decimal
    let glucoseColorScheme: GlucoseColorScheme
    let currentGlucoseTarget: Decimal
    let screenHours: Int16
    let isSmoothingEnabled: Bool
    var showGlucosePeaks: Bool = true
    var bolusDisplayThreshold: BolusDisplayThreshold? = nil

    private static let labelMargin: CGFloat = 4
    private static let labelDesiredOffset: CGFloat = 30
    private static let maxPlacementDistance: CGFloat = 80
    private static let glucoseDotSize: CGFloat = 8

    private static let barLabelHeight: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            if let plotAnchor = proxy.plotFrame {
                let plotRect = geo[plotAnchor]
                let layout = computeLabelLayout(plotRect: plotRect)
                let obstacles = layout.obstacles
                let boluses = layout.boluses
                let placed = showGlucosePeaks ? computePlacements(obstacles: obstacles, plotRect: plotRect) : []

                ZStack(alignment: .topLeading) {
                    ForEach(boluses.indices, id: \.self) { i in
                        let b = boluses[i]
                        Path { path in
                            path.move(to: b.anchor)
                            path.addLine(to: connectorAnchor(rect: b.rect, peakY: b.anchor.y))
                        }
                        .stroke(b.color, lineWidth: 0.6)
                        .opacity(0.65)

                        Text(b.text)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(b.color)
                            .fixedSize()
                            .position(x: b.rect.midX, y: b.rect.midY)
                    }

                    ForEach(placed.indices, id: \.self) { i in
                        let p = placed[i]
                        // Connector from peak point on the curve to the label edge.
                        Path { path in
                            path.move(to: CGPoint(x: p.peakX, y: p.peakY))
                            path.addLine(to: connectorAnchor(rect: p.rect, peakY: p.peakY))
                        }
                        .stroke(p.color, lineWidth: 0.75)
                        .opacity(0.75)

                        PeakLabelBadge(text: p.text, color: p.color)
                            .fixedSize()
                            .position(x: p.rect.midX, y: p.rect.midY)
                    }
                }
                .frame(width: plotRect.width, height: plotRect.height)
                .offset(x: plotRect.minX, y: plotRect.minY)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Placement

    private struct PlacedBolus {
        let rect: CGRect
        let anchor: CGPoint
        let text: String
        let color: Color
    }

    private struct PlacedPeak {
        let rect: CGRect
        let peakX: CGFloat
        let peakY: CGFloat
        let text: String
        let color: Color
    }

    /// Anchor on the label rect closest to the peak point — vertically above or below
    /// depending on which side of `peakY` the rect ended up on, clamped horizontally
    /// inside the rect to keep diagonal connectors short.
    private func connectorAnchor(rect: CGRect, peakY: CGFloat) -> CGPoint {
        let y = rect.midY <= peakY ? rect.maxY : rect.minY
        return CGPoint(x: rect.midX, y: y)
    }

    private func bolusAnchor(_ insulin: PumpEventStored, amount: Decimal) -> CGPoint? {
        guard let date = insulin.timestamp,
              let glucose = MainChartHelper.timeToNearestGlucose(
                  glucoseValues: glucoseData,
                  time: date.timeIntervalSince1970
              )?.glucose else { return nil }

        let value = units == .mgdL ? Decimal(glucose) : Decimal(glucose).asMmolL
        guard let x = proxy.position(forX: date),
              let y = proxy.position(forY: value) else { return nil }

        let height = MainChartHelper.bolusBarHeight(
            amount: amount,
            maxAmount: maxBolusValue
        )

        return CGPoint(
            x: x,
            y: y - height - MainChartHelper.Config.bolusBarSpacing
        )
    }

    private func computeLabelLayout(
        plotRect: CGRect
    ) -> (obstacles: [CGRect], boluses: [PlacedBolus]) {
        var obstacles = computeObstacles(plotRect: plotRect)
        let boluses = computeBolusPlacements(
            occupied: &obstacles, plotRect: plotRect
        )
        return (obstacles, boluses)
    }

    private func computeBolusPlacements(
        occupied: inout [CGRect],
        plotRect: CGRect
    ) -> [PlacedBolus] {
        guard let threshold = bolusDisplayThreshold else { return [] }
        let bounds = CGRect(origin: .zero, size: plotRect.size).insetBy(dx: 2, dy: 2)
        var result: [PlacedBolus] = []

        for insulin in insulinData {
            guard let bolus = insulin.bolus,
                  bolus.isExternal != true,
                  let amount = bolus.amount,
                  amount.decimalValue != 0,
                  amount.decimalValue >= threshold.rawValue,
                  let anchor = bolusAnchor(insulin, amount: amount.decimalValue)
            else { continue }

            let text = amount.decimalValue.formatted(.insulin)
            let width = max(CGFloat(24), CGFloat(text.count) * 7 + 4)

            guard let rect = placeBolusLabel(
                x: anchor.x, y: anchor.y,
                width: width, bounds: bounds,
                occupied: occupied
            ) else { continue }

            occupied.append(rect.insetBy(dx: -2, dy: -2))
            result.append(PlacedBolus(
                rect: rect, anchor: anchor,
                text: text,
                color: DarkFirePalette.tbr(amount.doubleValue)
            ))
        }
        return result
    }

    private func computePlacements(obstacles: [CGRect], plotRect: CGRect) -> [PlacedPeak] {
        var occupied = obstacles
        let bounds = CGRect(origin: .zero, size: plotRect.size).insetBy(dx: 4, dy: 4)
        let labelSize = CGSize(width: 40, height: 46)

        return peaks.compactMap { peak -> PlacedPeak? in
            let glucoseDecimal = Decimal(peak.glucose)
            let displayValue = units == .mgdL ? glucoseDecimal : glucoseDecimal.asMmolL
            guard let cx = proxy.position(forX: peak.date),
                  let cy = proxy.position(forY: displayValue) else { return nil }

            // Plot-relative coordinates
            let cxRel = cx
            let cyRel = cy

            let desiredCenterY: CGFloat
            let side: VerticalSide
            switch peak.type {
            case .max:
                desiredCenterY = cyRel - Self.labelDesiredOffset
                side = .above
            case .min:
                desiredCenterY = cyRel + Self.labelDesiredOffset
                side = .below
            case .none:
                desiredCenterY = cyRel
                side = .both
            }

            let desiredRect = CGRect(
                x: cxRel - labelSize.width / 2,
                y: desiredCenterY - labelSize.height / 2,
                width: labelSize.width,
                height: labelSize.height
            )

            let sortedObstacles = occupied.sorted { $0.minX < $1.minX }
            let candidates = [
                desiredRect,
                sortedObstacles.placeLabelCenter(
                    desiredRect: desiredRect,
                    verticalSide: side,
                    maxDistance: Self.maxPlacementDistance
                ),
                sortedObstacles.placeLabelCenter(
                    desiredRect: desiredRect,
                    verticalSide: .both,
                    maxDistance: Self.maxPlacementDistance
                )
            ].compactMap { $0 }

            guard let placedRect = candidates.first(where: { rect in
                bounds.contains(rect) && !occupied.contains(where: { $0.intersects(rect) })
            }) else { return nil }

            occupied.append(placedRect.insetBy(dx: -2, dy: -2))

            return PlacedPeak(
                rect: placedRect,
                peakX: cxRel,
                peakY: cyRel,
                text: formattedGlucose(Int(peak.glucose)),
                color: peakColor(glucose: glucoseDecimal)
            )
        }
    }

    // MARK: - Obstacles

    private var maxBolusValue: Decimal {
        let amounts = insulinData.compactMap { $0.bolus?.amount?.decimalValue }
        return max(1, amounts.max() ?? 1)
    }

    private var maxCarbsValue: Decimal {
        max(1, carbData.map { Decimal($0.carbs) }.max() ?? 1)
    }

    private func computeObstacles(plotRect _: CGRect) -> [CGRect] {
        var rects: [CGRect] = []
        let maxBolus = maxBolusValue
        let maxCarbs = maxCarbsValue

        // Glucose curve dots
        for g in glucoseData {
            guard let date = g.date else { continue }
            let glucoseDecimal = Decimal(g.glucose)
            let displayValue = units == .mgdL ? glucoseDecimal : glucoseDecimal.asMmolL
            guard let x = proxy.position(forX: date),
                  let y = proxy.position(forY: displayValue) else { continue }
            rects.append(CGRect(
                x: x - Self.glucoseDotSize / 2,
                y: y - Self.glucoseDotSize / 2,
                width: Self.glucoseDotSize,
                height: Self.glucoseDotSize
            ))
        }

        // Smoothed glucose line
        if isSmoothingEnabled {
            let points: [CGPoint] = glucoseData.sorted {
                ($0.date ?? .distantPast) < ($1.date ?? .distantPast)
            }.compactMap { item in
                guard let date = item.date,
                      let smoothed = item.smoothedGlucose,
                      smoothed != 0 else { return nil }
                let value = units == .mgdL ? smoothed.decimalValue : smoothed.decimalValue.asMmolL
                guard let x = proxy.position(forX: date),
                      let y = proxy.position(forY: value) else { return nil }
                return CGPoint(x: x, y: y)
            }

            for (a, b) in zip(points, points.dropFirst()) {
                let rect = CGRect(
                    x: min(a.x, b.x),
                    y: min(a.y, b.y),
                    width: abs(b.x - a.x),
                    height: abs(b.y - a.y)
                ).insetBy(dx: -4, dy: -4)
                rects.append(rect)
            }
        }

        // Bolus / SMB bars (extend up from curve)
        for insulin in insulinData {
            guard let bolus = insulin.bolus else { continue }
            let amount = (bolus.amount ?? 0 as NSDecimalNumber).decimalValue
            guard amount != 0 else { continue }
            let date = insulin.timestamp ?? Date()
            guard let glucose = MainChartHelper.timeToNearestGlucose(
                glucoseValues: glucoseData,
                time: date.timeIntervalSince1970
            )?.glucose else { continue }

            let displayValue = units == .mgdL ? Decimal(glucose) : Decimal(glucose).asMmolL
            guard let x = proxy.position(forX: date),
                  let y = proxy.position(forY: displayValue) else { continue }

            if bolus.isExternal == true {
                let externalValue = displayValue + MainChartHelper.bolusOffset(units: units)
                if let externalY = proxy.position(forY: externalValue) {
                    rects.append(CGRect(
                        x: x - 24,
                        y: externalY - 30,
                        width: 48,
                        height: 40
                    ))
                }
                continue
            }

            let barWidth = MainChartHelper.bolusBarWidth(
                amount: amount,
                minimumSMB: MainChartHelper.Config.smbWidthThreshold,
                screenHours: screenHours
            )
            let barHeight = MainChartHelper.bolusBarHeight(amount: amount, maxAmount: maxBolus)
            let labelHeight = bolusDisplayThreshold == nil
                ? MainChartHelper.Config.bolusAnnotationSpacing + Self.barLabelHeight
                : 0
            let totalHeight = MainChartHelper.Config.bolusBarSpacing + barHeight + labelHeight
            let obstacleWidth = bolusDisplayThreshold == nil
                ? max(barWidth, 34)
                : barWidth + 4
            rects.append(CGRect(
                x: x - obstacleWidth / 2,
                y: y - totalHeight,
                width: obstacleWidth,
                height: totalHeight
            ))
        }

        // Carb bars (extend down from curve)
        for carb in carbData {
            let date = carb.date ?? Date()
            guard let glucose = MainChartHelper.timeToNearestGlucose(
                glucoseValues: glucoseData,
                time: date.timeIntervalSince1970
            )?.glucose else { continue }

            let displayValue = units == .mgdL ? Decimal(glucose) : Decimal(glucose).asMmolL
            guard let x = proxy.position(forX: date),
                  let y = proxy.position(forY: displayValue) else { continue }

            let barHeight = MainChartHelper.carbBarHeight(amount: Decimal(carb.carbs), maxAmount: maxCarbs)
            let totalHeight = MainChartHelper.Config.carbBarSpacing + barHeight + MainChartHelper.Config
                .carbAnnotationSpacing + Self.barLabelHeight
            rects.append(CGRect(
                x: x - max(MainChartHelper.Config.carbBarWidth, 30) / 2,
                y: y,
                width: max(MainChartHelper.Config.carbBarWidth, 30),
                height: totalHeight
            ))
        }

        return rects
    }

    // MARK: - Helpers

    private func peakColor(glucose: Decimal) -> Color {
        DarkFirePalette.glucose(Double(glucose))
    }

    private func formattedGlucose(_ glucose: Int) -> String {
        glucose.formatted(for: units)
    }
}

/// Shared peak-label badge used by `PeakLabelsOverlay` for both highs and lows.
///
/// Light mode keeps the current high-contrast design (`.primary` text on a
/// tinted fill with a faint primary stroke). Dark mode uses the original
/// pre-bars design (colored text on a faint colored fill, no stroke).
struct PeakLabelBadge: View {
    let text: String
    let color: Color

    var body: some View {
        ZStack {
            PeakFlameShape()
                .fill(Color.black)

            PeakFlameShape()
                .stroke(color.opacity(0.35), lineWidth: 3)
                .blur(radius: 2)

            PeakFlameShape()
                .stroke(color, lineWidth: 1.2)

            Text(text)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(width: 29)
                .offset(y: 8)
        }
        .frame(width: 36, height: 42)
    }
}

struct PeakFlameShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height

        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * w,
                    y: rect.minY + y * h)
        }

        var path = Path()
        path.move(to: p(0.48, 0.02))
        path.addCurve(to: p(0.72, 0.43),
                      control1: p(0.80, 0.24),
                      control2: p(0.49, 0.31))
        path.addQuadCurve(to: p(0.83, 0.25),
                          control: p(0.84, 0.35))
        path.addCurve(to: p(0.50, 0.98),
                      control1: p(1.16, 0.65),
                      control2: p(0.96, 0.98))
        path.addCurve(to: p(0.13, 0.43),
                      control1: p(0.04, 0.98),
                      control2: p(-0.09, 0.69))
        path.addQuadCurve(to: p(0.30, 0.48),
                          control: p(0.18, 0.60))
        path.addCurve(to: p(0.48, 0.02),
                      control1: p(0.29, 0.25),
                      control2: p(0.54, 0.23))
        path.closeSubpath()
        return path
    }
}


private extension PeakLabelsOverlay {
    func placeBolusLabel(
        x: CGFloat, y: CGFloat, width: CGFloat,
        bounds: CGRect, occupied: [CGRect]
    ) -> CGRect? {
        let desired = CGRect(x: x - width / 2, y: y - 16, width: width, height: 14)
        let candidates = [
            desired,
            occupied.placeLabelCenter(desiredRect: desired, verticalSide: .above, maxDistance: 60, verticalWeight: 0.8),
            occupied.placeLabelCenter(desiredRect: desired, verticalSide: .both, maxDistance: 60)
        ].compactMap { $0 }
        return candidates.first { rect in
            bounds.contains(rect) && !occupied.contains { $0.intersects(rect) }
        }
    }
}
