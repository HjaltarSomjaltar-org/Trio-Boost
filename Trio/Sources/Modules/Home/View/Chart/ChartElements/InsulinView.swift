import Charts
import Foundation
import SwiftUI

struct InsulinView: ChartContent {
    let glucoseData: [GlucoseStored]
    let insulinData: [PumpEventStored]
    let units: GlucoseUnits
    let bolusDisplayThreshold: BolusDisplayThreshold
    let screenHours: Int16

    private var maxBolusValue: Decimal {
        max(1, insulinData.compactMap {
            $0.bolus?.amount?.decimalValue
        }.max() ?? 1)
    }

    var body: some ChartContent {
        ForEach(insulinData) { insulin in
            let amount = insulin.bolus?.amount ?? 0 as NSDecimalNumber
            let bolusDate = insulin.timestamp ?? Date()
            let dose = amount.decimalValue
            let bolusColor = DarkFirePalette.tbr(amount.doubleValue)

            if amount != 0, let glucose = MainChartHelper.timeToNearestGlucose(
                glucoseValues: glucoseData,
                time: bolusDate.timeIntervalSince1970
            )?.glucose {
                let baseY = units == .mgdL
                    ? Decimal(glucose)
                    : Decimal(glucose).asMmolL

                if insulin.bolus?.isExternal == true {
                    PointMark(
                        x: .value("Time", bolusDate, unit: .second),
                        y: .value("Value", baseY + MainChartHelper.bolusOffset(units: units))
                    )
                    .symbol {
                        Image(systemName: "rhombus.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.purple)
                    }
                    .annotation(position: .top) {
                        Text(dose.formatted(.insulin))
                            .font(.caption2)
                            .foregroundStyle(Color.purple)
                    }
                } else {
                    PointMark(
                        x: .value("Time", bolusDate, unit: .second),
                        y: .value("Value", baseY)
                    )
                    .symbolSize(0)
                    .annotation(
                        position: .top,
                        alignment: .center,
                        spacing: MainChartHelper.Config.bolusBarSpacing
                    ) {
                        VStack(spacing: MainChartHelper.Config.bolusAnnotationSpacing) {
                            if dose >= bolusDisplayThreshold.rawValue {
                                Text(dose.formatted(.insulin))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(bolusColor)
                                    .fixedSize()
                            }

                            DownArrowBarShape()
                                .fill(bolusColor)
                                .frame(
                                    width: MainChartHelper.bolusBarWidth(
                                        amount: dose,
                                        minimumSMB: MainChartHelper.Config.smbWidthThreshold,
                                        screenHours: screenHours
                                    ),
                                    height: MainChartHelper.bolusBarHeight(
                                        amount: dose,
                                        maxAmount: maxBolusValue
                                    )
                                )
                        }
                    }
                }
            }
        }
    }
}
