import Charts
import Foundation
import SwiftUI

struct CarbView: ChartContent {
    let glucoseData: [GlucoseStored]
    let units: GlucoseUnits
    let carbData: [CarbEntryStored]
    let fpuData: [CarbEntryStored]
    let minValue: Decimal
    let screenHours: Int16

    private var maxCarbsValue: Decimal {
        max(1, carbData.map { Decimal($0.carbs) }.max() ?? 1)
    }

    private var carbColor: Color {
        Color(red: 1, green: 0.761, blue: 0.302)
    }

    var body: some ChartContent {
        drawCarbs()
        drawFpus()
    }

    private func drawCarbs() -> some ChartContent {
        ForEach(carbData) { carb in
            let carbAmount = carb.carbs
            let carbDate = carb.date ?? Date()
            let amount = Decimal(carbAmount)

            if let glucose = MainChartHelper.timeToNearestGlucose(
                glucoseValues: glucoseData,
                time: carbDate.timeIntervalSince1970
            )?.glucose {
                let baseY = units == .mgdL
                    ? Decimal(glucose)
                    : Decimal(glucose).asMmolL

                PointMark(
                    x: .value("Time", carbDate, unit: .second),
                    y: .value("Value", baseY)
                )
                .symbolSize(0)
                .annotation(
                    position: .bottom,
                    alignment: .center,
                    spacing: MainChartHelper.Config.carbBarSpacing
                ) {
                    VStack(spacing: MainChartHelper.Config.carbAnnotationSpacing) {
                        UpArrowBarShape()
                            .fill(carbColor)
                            .frame(
                                width: MainChartHelper.carbBarWidth(
                                    amount: amount,
                                    minimumSMB: MainChartHelper.Config.smbWidthThreshold,
                                    screenHours: screenHours
                                ),
                                height: max(0, MainChartHelper.carbBarHeight(
                                    amount: amount,
                                    maxAmount: maxCarbsValue
                                ))
                            )

                        Text(Formatter.integerFormatter.string(
                            from: carbAmount as NSNumber
                        ) ?? "")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(carbColor)
                            .fixedSize()
                    }
                }
            }
        }
    }

    private func drawFpus() -> some ChartContent {
        ForEach(fpuData, id: \.id) { fpu in
            let fpuAmount = fpu.carbs
            let size = (MainChartHelper.Config.fpuSize + CGFloat(fpuAmount) * MainChartHelper.Config.carbsScale) * 1.8
            let yPosition = minValue

            PointMark(
                x: .value("Time", fpu.date ?? Date(), unit: .second),
                y: .value("Value", yPosition)
            )
            .symbolSize(size)
            .foregroundStyle(Color.brown)
        }
    }
}
