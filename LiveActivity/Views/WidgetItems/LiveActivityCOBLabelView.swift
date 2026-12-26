import Foundation
import SwiftUI
import WidgetKit

/// Actual temporary basal from the pump snapshot. No suggestion or fake zero.
struct LiveActivityTBRLabelView: View {
    var context: ActivityViewContext<LiveActivityAttributes>

    private var currentRate: Double? {
        guard !context.isStale,
              let expires = context.state.precisionTempBasalEndsAt, expires > Date(),
              let rate = context.state.precisionTempBasalRate else { return nil }
        return rate
    }

    var body: some View {
        VStack(spacing: 2) {
            Group {
                if let rate = currentRate {
                    Text(rate.formatted(.number.precision(.fractionLength(0...2))) + " U/h")
                        .foregroundStyle(DarkFireLiveActivityPalette.tbr(rate))
                } else {
                    Text("--").foregroundStyle(.secondary)
                }
            }
            .font(.subheadline.weight(.bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            HStack(spacing: 3) {
                Image(systemName: "waveform.path").accessibilityHidden(true)
                Text(context.state.precisionManualTempBasal == true && currentRate != nil ? "Manual" : "TBR")
            }
            .font(.caption)
            .foregroundStyle(.primary)
        }
    }
}
