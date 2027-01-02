import Foundation
import SwiftUI
import WidgetKit

/// Actual temporary basal from the pump snapshot. No suggestion or fake zero.
struct LiveActivityTBRLabelView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var inline: Bool = false
    var compact: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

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

    private var deepBlueEdge: Color {
        colorScheme == .dark && contrast != .increased && (currentRate ?? 0) >= 2
            ? Color.white.opacity(0.42) : .clear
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
            HStack(spacing: compact ? 2 : 4) {
                Image(systemName: "waveform.path")
                    .foregroundStyle(rateColor)
                    .shadow(color: deepBlueEdge, radius: 0.6)
                    .accessibilityHidden(true)
                Text(title).foregroundStyle((context.state.decorativeTheme ?? .blackGold).neutral())
                value.shadow(color: deepBlueEdge, radius: 0.6)
            }
            .font(.system(size: compact ? 10 : 16, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        } else {
            VStack(spacing: 2) {
                value
                    .font(.subheadline.weight(.bold))
                    .shadow(color: deepBlueEdge, radius: 0.6)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                HStack(spacing: 3) {
                    Image(systemName: "waveform.path")
                        .foregroundStyle(rateColor)
                        .shadow(color: deepBlueEdge, radius: 0.6)
                        .accessibilityHidden(true)
                    Text(title).foregroundStyle((context.state.decorativeTheme ?? .blackGold).neutral())
                }
                .font(.caption)
            }
        }
    }
}
