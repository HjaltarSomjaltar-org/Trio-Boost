import Foundation
import SwiftUI
import WidgetKit

struct LiveActivityIOBLabelWatchView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var additionalState: LiveActivityAttributes.ContentAdditionalState
    var compact: Bool = false

    private var bolusFormatter: NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 1
        return formatter
    }

    var body: some View {
        (
            Text(bolusFormatter.string(from: additionalState.iob as NSNumber) ?? "--").fontWeight(.bold) +
                Text(" ") + Text(String(localized: "U", comment: "Insulin unit"))
        )
        .font(compact ? .system(size: 10) : .callout)
        .foregroundStyle(context.isStale ? Color.secondary : DarkFireLiveActivityPalette.iob(NSDecimalNumber(decimal: additionalState.iob).doubleValue))
        .strikethrough(context.isStale, pattern: .solid, color: .red.opacity(0.6))
        .minimumScaleFactor(0.5)
        .lineLimit(1)
    }
}
