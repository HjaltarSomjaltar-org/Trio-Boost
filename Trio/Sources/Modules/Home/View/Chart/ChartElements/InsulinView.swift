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
    var timelineLanes: Int = 0

    var body: some ChartContent {
        drawBoluses()
    }

    /// Stagger labels on the horizontal time scale, not the insulin or glucose scale.
    /// No amount is dropped; the caller's existing label threshold still applies.
    private func annotationLanes() -> [NSManagedObjectID: Int] {
        guard plotWidth > 0, plotDuration > 0 else { return [:] }
        let secondsPerPoint = plotDuration / Double(plotWidth)
        let sorted = insulinData.sorted {
            ($0.timestamp ?? .distantPast) < ($1.timestamp ?? .distantPast)
        }
        var ends = Array(repeating: -Double.infinity, count: max(1, timelineLanes > 0 ? timelineLanes : 7))
        var lanes: [NSManagedObjectID: Int] = [:]
        for insulin in sorted {
            guard let date = insulin.timestamp, let amount = insulin.bolus?.amount,
                  amount.decimalValue != 0, amount.decimalValue >= bolusDisplayThreshold.rawValue else { continue }
            let label = amount.decimalValue.formatted(.insulin)
            let halfWidth = max(15, Double(label.count + (timelineLanes > 0 ? 2 : 0)) * 3.2 + 3) * secondsPerPoint
            let time = date.timeIntervalSince1970
            let start = time - halfWidth
            // At extreme zoom-out all lanes may be occupied. Reuse the earliest cleared
            // lane rather than hiding a dose; pinching in gives the annotations more room.
            let lane = ends.firstIndex(where: { $0 <= start })
                ?? ends.indices.min(by: { ends[$0] < ends[$1] }) ?? 0
            ends[lane] = time + halfWidth
            lanes[insulin.objectID] = lane
        }
        return lanes
    }

    private func drawBoluses() -> some ChartContent {
        let lanes = annotationLanes()
        return ForEach(insulinData) { insulin in
            let amount = insulin.bolus?.amount ?? 0 as NSDecimalNumber
            let bolusDate = insulin.timestamp ?? Date.distantPast
            let isExternal = insulin.bolus?.isExternal == true
            // Exactly the V5 dose-dependent ramp for pump-delivered boluses.
            // Externally administered insulin keeps the V5 purple identity.
            let bolusColor = isExternal ? Color.purple : DarkFirePalette.tbr(amount.doubleValue)

            if timelineLanes > 0, amount != 0, insulin.timestamp != nil {
                let lane = Double(lanes[insulin.objectID] ?? 0) + 1
                PointMark(x: .value("Time", bolusDate, unit: .second), y: .value("Lane", lane))
                    .symbol {
                        Image(systemName: isExternal ? "rhombus.fill" : "diamond.fill")
                            .font(.system(size: 6, weight: .semibold))
                            .foregroundStyle(bolusColor)
                    }
                    .annotation(position: .bottom, spacing: 1) {
                        if amount.decimalValue >= bolusDisplayThreshold.rawValue {
                            Text(amount.decimalValue.formatted(.insulin) + " U")
                                .font(.system(size: 8, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Color.primary)
                                .fixedSize()
                        }
                    }
            } else if amount != 0, insulin.timestamp != nil, let glucose = MainChartHelper.timeToNearestGlucose(
                glucoseValues: glucoseData,
                time: bolusDate.timeIntervalSince1970
            )?.glucose {
                let yPosition = (units == .mgdL ? Decimal(glucose) : Decimal(glucose).asMmolL) + MainChartHelper
                    .bolusOffset(units: units)
                let size = (MainChartHelper.Config.bolusSize + CGFloat(truncating: amount) * MainChartHelper.Config.bolusScale)

                PointMark(
                    x: .value("Time", bolusDate, unit: .second),
                    y: .value("Value", yPosition)
                )
                .symbol {
                    Image(systemName: isExternal ? "rhombus.fill" : "diamond.fill")
                        .font(.system(size: size * 0.85, weight: .semibold))
                        .foregroundStyle(bolusColor)
                        .shadow(color: bolusColor.opacity(0.35), radius: 1)
                }

                PointMark(
                    x: .value("Time", bolusDate, unit: .second),
                    y: .value("Value", yPosition)
                )
                .symbolSize(0)
                .annotation(position: .top, spacing: 2) {
                    if amount.decimalValue >= bolusDisplayThreshold.rawValue {
                        let lane = lanes[insulin.objectID] ?? 0
                        VStack(spacing: 1) {
                            Text(amount.decimalValue.formatted(.insulin))
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(Color.primary)
                                .fixedSize()
                            if lane > 0 {
                                Rectangle()
                                    .fill(bolusColor.opacity(0.45))
                                    .frame(width: 0.7, height: CGFloat(lane) * 11)
                            }
                        }
                    }
                }
            }
        }
    }
}
