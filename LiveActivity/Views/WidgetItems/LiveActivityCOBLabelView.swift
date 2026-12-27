import Foundation
import SwiftUI
import WidgetKit

/// Actual temporary basal from the pump snapshot. No suggestion or fake zero.
struct LiveActivityTBRLabelView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var inline: Bool = false

    private var currentRate: Double? {
        guard !context.isStale,
              let expires = context.state.precisionTempBasalEndsAt, expires > Date(),
              let rate = context.state.precisionTempBasalRate else { return nil }
        return rate
    }

    private var title: String { context.state.precisionManualTempBasal == true && currentRate != nil ? "Manual" : "TBR" }

    private var rateColor: Color {
        currentRate.map(DarkFireLiveActivityPalette.tbr) ?? .secondary
    }

    private var value: Text {
        if let rate = currentRate {
            Text(rate.formatted(.number.precision(.fractionLength(0...2))) + " U/h")
                .foregroundStyle(rateColor)
        } else {
            Text("--").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder var body: some View {
        if inline {
            HStack(spacing: 4) {
                Image(systemName: "waveform.path").foregroundStyle(rateColor).accessibilityHidden(true)
                Text(title)
                value
            }
            .font(.system(size: 16, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        } else {
            VStack(spacing: 2) {
                value
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                HStack(spacing: 3) {
                    Image(systemName: "waveform.path").accessibilityHidden(true)
                    Text(title)
                }
                .font(.caption)
                .foregroundStyle(.primary)
            }
        }
    }
}
