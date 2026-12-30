import Charts
import CoreData
import Foundation
import SwiftUI

struct InsulinView: ChartContent {
    let glucoseData: [GlucoseStored]
    let insulinData: [PumpEventStored]
    let units: GlucoseUnits
    let bolusDisplayThreshold: BolusDisplayThreshold
    var plotWidth: CGFloat = 0
    var plotDuration: TimeInterval = 0
    var plotHeight: CGFloat = 0
    var glucoseYDomain: ClosedRange<Decimal> = 0 ... 400

    var body: some ChartContent {
        drawBoluses()
    }

    private func markerY(_ date: Date) -> Decimal? {
        guard let glucose = MainChartHelper.timeToNearestGlucose(
            glucoseValues: glucoseData,
            time: date.timeIntervalSince1970
        )?.glucose else { return nil }
        return (units == .mgdL ? Decimal(glucose) : Decimal(glucose).asMmolL)
            + MainChartHelper.bolusOffset(units: units)
    }

    /// Keep every original dose marker at its exact timestamp and CGM-relative
    /// position. Only arrange annotations: never merge or change dose amounts.
    /// If every label lane is occupied, the diamond remains visible; zooming
    /// in or opening History reveals the dose rather than drawing unreadable text.
    private func annotationLanes() -> [NSManagedObjectID: Int] {
        let span = NSDecimalNumber(decimal: glucoseYDomain.upperBound - glucoseYDomain.lowerBound).doubleValue
        let lower = NSDecimalNumber(decimal: glucoseYDomain.lowerBound).doubleValue
        guard plotWidth > 0, plotDuration > 0, plotHeight > 0, span > 0 else { return [:] }

        let pointsPerSecond = Double(plotWidth) / plotDuration
        let sorted = insulinData.sorted {
            ($0.timestamp ?? .distantPast) < ($1.timestamp ?? .distantPast)
        }
        let origin = sorted.first?.timestamp ?? .distantPast
        var occupied: [CGRect] = []
        var lanes: [NSManagedObjectID: Int] = [:]
        for insulin in sorted {
            guard let date = insulin.timestamp, let amount = insulin.bolus?.amount,
                  amount.decimalValue != 0, amount.decimalValue >= bolusDisplayThreshold.rawValue,
                  let y = markerY(date) else { continue }
            let x = CGFloat(date.timeIntervalSince(origin) * pointsPerSecond)
            let anchorY = plotHeight * CGFloat(1 - (NSDecimalNumber(decimal: y).doubleValue - lower) / span)
            let markerSize = (MainChartHelper.Config.bolusSize + CGFloat(truncating: amount) * MainChartHelper.Config.bolusScale) * 0.85
            let label = amount.decimalValue.formatted(.insulin)
            let width = max(CGFloat(20), CGFloat(label.count) * 6.0 + 8)
            // Discard distant rectangles to keep repeated chart layout cheap.
            occupied.removeAll { $0.maxX < x - 60 }
            for lane in 0..<7 {
                let top = anchorY - markerSize / 2 - 5 - CGFloat(lane) * 14 - 13
                let rect = CGRect(x: x - width / 2, y: top, width: width, height: 15)
                guard top >= 1, !occupied.contains(where: { $0.intersects(rect) }) else { continue }
                lanes[insulin.objectID] = lane
                occupied.append(rect)
                break
            }
        }
        return lanes
    }

    // The peak overlay reads the same lane assignment and marker geometry;
    // no change to the original dose marks or annotation layout.
    func peakLabelObstacles(proxy: ChartProxy) -> [CGRect] {
        let lanes = annotationLanes()
        var rects: [CGRect] = []
        for insulin in insulinData {
            guard let date = insulin.timestamp, let amount = insulin.bolus?.amount,
                  amount.decimalValue != 0, let y = markerY(date),
                  let px = proxy.position(forX: date), let py = proxy.position(forY: y)
            else { continue }
            let size = (MainChartHelper.Config.bolusSize + CGFloat(truncating: amount) * MainChartHelper.Config.bolusScale) * 0.85
            let markerSize = max(size, 6)
            rects.append(CGRect(x: px - markerSize / 2, y: py - markerSize / 2,
                                width: markerSize, height: markerSize).insetBy(dx: -2, dy: -2))
            if let lane = lanes[insulin.objectID], amount.decimalValue >= bolusDisplayThreshold.rawValue {
                let width = max(CGFloat(20), CGFloat(amount.decimalValue.formatted(.insulin).count) * 6 + 8)
                let height = CGFloat(lane) * 14 + 17
                rects.append(CGRect(x: px - width / 2, y: py - markerSize / 2 - 5 - height,
                                    width: width, height: height + 5).insetBy(dx: -2, dy: -2))
            }
        }
        return rects
    }

    private func drawBoluses() -> some ChartContent {
        let lanes = annotationLanes()
        return ForEach(insulinData) { insulin in
            let amount = insulin.bolus?.amount ?? 0 as NSDecimalNumber
            let bolusDate = insulin.timestamp ?? Date.distantPast
            let isExternal = insulin.bolus?.isExternal == true
            // The original V5 dose-dependent ramp; external doses remain purple.
            let bolusColor = isExternal ? Color.purple : DarkFirePalette.tbr(amount.doubleValue)
            if amount != 0, insulin.timestamp != nil, let yPosition = markerY(bolusDate) {
                let size = (MainChartHelper.Config.bolusSize + CGFloat(truncating: amount) * MainChartHelper.Config.bolusScale) * 0.85
                PointMark(
                    x: .value("Time", bolusDate, unit: .second),
                    y: .value("Value", yPosition)
                )
                .symbol {
                    Image(systemName: isExternal ? "rhombus.fill" : "diamond.fill")
                        .font(.system(size: size, weight: .semibold))
                        .foregroundStyle(bolusColor)
                }

                if amount.decimalValue >= bolusDisplayThreshold.rawValue, let lane = lanes[insulin.objectID] {
                    PointMark(
                        x: .value("Time", bolusDate, unit: .second),
                        y: .value("Value", yPosition)
                    )
                    .symbolSize(0)
                    .annotation(position: .top, spacing: size / 2 + 3) {
                        VStack(spacing: 1) {
                            Text(amount.decimalValue.formatted(.insulin))
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(BlackGoldChrome.text)
                                .fixedSize()
                            if lane > 0 {
                                Rectangle()
                                    .fill(bolusColor.opacity(0.55))
                                    .frame(width: 0.7, height: CGFloat(lane) * 14)
                            }
                        }
                    }
                }
            }
        }
    }
}
