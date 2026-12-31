import ActivityKit
import Foundation
import SwiftUI
import WidgetKit

struct LiveActivityView: View {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.isWatchOS) var isWatchOS
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var context: ActivityViewContext<LiveActivityAttributes>

    private var hasStaticColorScheme: Bool {
        context.state.glucoseColorScheme == "staticColor"
    }

    private var glucoseColor: Color {
        context.state.glucoseColor
    }

    private var champagneText: Color {
        (context.state.decorativeTheme ?? .blackGold).neutral()
    }

    private var precisionGold: Color {
        colorScheme == .dark ? (context.state.decorativeTheme ?? .blackGold).metal(0.92, 0.73, 0.30) : (context.state.decorativeTheme ?? .blackGold).metal(0.52, 0.31, 0.04)
    }

    private var precisionBrand: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                ZStack {
                    ForEach(0..<3) { index in
                        Ellipse().stroke(precisionGold, lineWidth: 1.4)
                            .frame(width: 7, height: 15)
                            .offset(y: -2)
                            .rotationEffect(.degrees(Double(index) * 120))
                    }
                }
                .frame(width: 23, height: 23)
                .accessibilityHidden(true)
                (Text("Trio ") + Text("Boost").italic())
                    .font(.system(size: 17, weight: .bold, design: .default))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .foregroundStyle(precisionGold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var precisionBoostMessage: some View {
        if let boost = context.state.boost {
            LiveActivityBoostView(boost: boost, twoLinePrecision: true)
        }
    }

    @ViewBuilder private var precisionSingleLineBoostMessage: some View {
        if let boost = context.state.boost {
            LiveActivityBoostView(boost: boost, singleLinePrecision: true)
        }
    }

    private var precisionDivider: some View {
        Rectangle().fill(precisionGold.opacity(0.58))
            .frame(width: 0.8, height: 28)
            .accessibilityHidden(true)
    }

    private func precisionHeader(font: Font, compact: Bool = false) -> some View {
        HStack(spacing: 6) {
            precisionBrand
                .frame(minWidth: 105, maxWidth: .infinity, alignment: .leading)
            precisionDivider
            HStack(alignment: .center, spacing: 4) {
                VStack(spacing: 1) {
                    Text(context.state.bg)
                        .font(font)
                        .fontWeight(.heavy)
                        .monospacedDigit()
                        .foregroundStyle(glucoseColor)
                        .strikethrough(context.isStale, pattern: .solid, color: .red.opacity(0.65))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if !compact {
                        Text(context.state.unit)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                VStack(spacing: 1) {
                    if !context.isStale, let trend = context.state.direction {
                        Text(trend)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(glucoseColor)
                            .lineLimit(1).minimumScaleFactor(0.55)
                    }
                    LiveActivityGlucoseDeltaLabelView(context: context, glucoseColor: glucoseColor)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
            }
            .frame(minWidth: 96, maxWidth: 130)
            .layoutPriority(1)
            precisionDivider
            VStack(spacing: 2) {
                if compact {
                    Text(context.state.unit)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(champagneText)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
                if let date = context.state.date {
                    Text(date, style: .timer)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(context.isStale ? Color.secondary : champagneText)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    if !compact {
                        Text("Age")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("–").foregroundStyle(.secondary)
                }
            }
            .frame(width: 47)
        }
    }

    private var precisionMetricRail: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                let value = NSDecimalNumber(decimal: context.state.detailedViewState.iob).doubleValue
                let color = context.isStale ? Color.secondary : DarkFireLiveActivityPalette.iob(value)
                Image(systemName: "syringe.fill").foregroundStyle(color).accessibilityHidden(true)
                Text("IOB").foregroundStyle(champagneText)
                Text(value.formatted(.number.precision(.fractionLength(1...2))) + " U")
                    .foregroundStyle(color)
                    .strikethrough(context.isStale, pattern: .solid, color: .red.opacity(0.6))
            }
            .font(.system(size: 16, weight: .semibold))
            .monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.65)
            .frame(maxWidth: .infinity)
            Rectangle().fill(precisionGold.opacity(0.42)).frame(width: 0.65, height: 16).accessibilityHidden(true)
            LiveActivityTBRLabelView(context: context, inline: true)
                .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 1)
    }

    private var precisionDefaultOrder: Bool {
        // A wide glucose widget consumes two of the old configuration slots.
        // On this theme the ordinary BG/IOB/updated arrangement is normalized
        // to the approved header + IOB/TBR rail, even if COB was previously hidden.
        // Other explicit widget choices (e.g. TDD) retain their custom arrangement.
        let items = context.state.detailedViewState.widgetItems.filter {
            $0 != .wideContinuation && $0 != .empty
        }
        let glucoseSlots: [LiveActivityAttributes.LiveActivityItem] = [
            .currentGlucose, .currentGlucoseLarge, .currentGlucoseColored, .currentGlucoseLargeUncolored,
            .currentGlucoseWide, .currentGlucoseWideUncolored
        ]
        let ordinarySlots = glucoseSlots + [.iob, .cob, .updatedLabel]
        return items.contains(where: { glucoseSlots.contains($0) })
            && items.allSatisfy { ordinarySlots.contains($0) }
    }

    // The small ActivityFamily is shared by CarPlay and the Apple Watch Smart Stack.
    // Keep the existing glucose, insulin and timestamp semantics and fit the chart
    // to the available host width rather than to the iPhone's screen width.
    private var precisionSmallHeader: some View {
        HStack(spacing: 3) {
            Text(context.state.bg)
                .font(.system(size: 23, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(context.isStale ? Color.secondary : glucoseColor)
                .strikethrough(context.isStale, pattern: .solid, color: .red.opacity(0.65))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let trend = context.state.direction {
                Text(trend)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(context.isStale ? Color.secondary : glucoseColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Text(context.state.change)
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(context.isStale ? Color.secondary : glucoseColor)
                .strikethrough(context.isStale, pattern: .solid, color: .red.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 4)
            LiveActivityUpdatedLabelView(context: context, isDetailedLayout: true)
        }
        .lineLimit(1)
        .layoutPriority(2)
    }

    private var precisionSmallMetrics: some View {
        // CarPlay / small ActivityFamily: compact secondary metrics leave the chart more room.
        HStack(spacing: 4) {
            HStack(spacing: 2) {
                Text("IOB")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle((context.state.decorativeTheme ?? .blackGold).neutral())
                LiveActivityIOBLabelWatchView(context: context, additionalState: context.state.detailedViewState, compact: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle()
                .fill((context.state.decorativeTheme ?? .blackGold).metal(0.79, 0.61, 0.26).opacity(0.75))
                .frame(width: 0.8, height: 9)
                .accessibilityHidden(true)
            LiveActivityTBRLabelView(context: context, inline: true, compact: true)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .layoutPriority(2)
    }

    @ViewBuilder private var precisionSmallBoostMessage: some View {
        // Use the very same phase and dose strings as the ordinary Live Activity.
        // Never show a stale recommendation, or a clipped dose/limit message.
        if !context.isStale, let boost = context.state.boost {
            ViewThatFits(in: .horizontal) {
                LiveActivityBoostView(boost: boost, smallPresentation: true)
                    .fixedSize(horizontal: true, vertical: false)
                LiveActivityBoostView(boost: boost, smallPresentation: true, phaseOnly: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
        }
    }

    private func precisionSmallCard<Content: View>(_ content: Content) -> some View {
        content
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle((context.state.decorativeTheme ?? .blackGold).neutral())
            .background(Color.black)
            .overlay {
                let shape = RoundedRectangle(cornerRadius: 10)
                ZStack {
                    shape.strokeBorder(
                        LinearGradient(stops: [
                            .init(color: (context.state.decorativeTheme ?? .blackGold).metal(0.53, 0.35, 0.12), location: 0),
                            .init(color: (context.state.decorativeTheme ?? .blackGold).metal(0.83, 0.67, 0.34), location: 0.18),
                            .init(color: (context.state.decorativeTheme ?? .blackGold).metal(0.99, 0.92, 0.71), location: 0.29),
                            .init(color: (context.state.decorativeTheme ?? .blackGold).metal(0.53, 0.35, 0.12), location: 0.40),
                            .init(color: (context.state.decorativeTheme ?? .blackGold).metal(0.92, 0.73, 0.30), location: 0.62),
                            .init(color: (context.state.decorativeTheme ?? .blackGold).metal(0.83, 0.67, 0.34), location: 0.75),
                            .init(color: (context.state.decorativeTheme ?? .blackGold).metal(0.53, 0.35, 0.12), location: 1)
                        ], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1.8
                    )
                    if contrast != .increased && !reduceTransparency {
                        PrecisionActivityBrushedGold()
                            .mask { shape.strokeBorder(Color.white, lineWidth: 1.8) }
                    }
                    shape.inset(by: 1.3)
                        .strokeBorder((context.state.decorativeTheme ?? .blackGold).metal(0.97, 0.88, 0.59).opacity(0.7), lineWidth: 0.45)
                }
                .padding(1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .environment(\.colorScheme, .dark)
            .privacySensitive()
            .activityBackgroundTint(.black)
    }

    var body: some View {
        if isWatchOS, context.state.isInitialState {
            precisionSmallCard(
                Text("Live Activity Expired. Open Trio to Refresh")
                    .font(.callout.weight(.semibold))
                    .minimumScaleFactor(0.65)
            )
        } else if isWatchOS, context.state.useDetailedViewWatchOS {
            precisionSmallCard(
                VStack(spacing: 1) {
                    precisionSmallHeader
                    precisionSmallMetrics
                    precisionSmallBoostMessage
                    LiveActivityChartView(context: context, additionalState: context.state.detailedViewState)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 20, maxHeight: .infinity)
                }
            )

        } else if isWatchOS {
            precisionSmallCard(
                VStack(spacing: 2) {
                    HStack {
                        LiveActivityBGLabelLargeView(
                            context: context,
                            glucoseColor: glucoseColor
                        )
                        Spacer()
                        VStack {
                            LiveActivityGlucoseDeltaLabelView(
                                context: context,
                                glucoseColor: .primary
                            )
                            LiveActivityUpdatedLabelView(context: context, isDetailedLayout: false)
                        }
                    }
                    precisionSmallBoostMessage
                }
            )

        } else if context.state.isInitialState {
            Text("Live Activity Expired. Open Trio to Refresh")
                .minimumScaleFactor(0.5)
                .addLiveActivityModifiers(isWatchOS: false)
        } else if context.state.useDetailedViewIOS {
            VStack(spacing: 1) {
                let widgetItems = context.state.detailedViewState.widgetItems.filter { $0 != .wideContinuation }

                if precisionDefaultOrder {
                    precisionHeader(font: .system(size: 28, weight: .bold, design: .default), compact: true)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(3)
                    precisionSingleLineBoostMessage
                        .layoutPriority(2)
                    Rectangle().fill(precisionGold.opacity(0.6)).frame(height: 0.8).accessibilityHidden(true)
                    precisionMetricRail
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(2)
                } else {
                    precisionBrand
                    precisionSingleLineBoostMessage
                    HStack {
                    if widgetItems.contains(where: { $0 != .empty }) {
                        ForEach(
                            Array(widgetItems.enumerated()),
                            id: \.offset
                        ) { index, widgetItem in
                            switch widgetItem {
                            case .currentGlucose:
                                VStack {
                                    LiveActivityBGLabelView(
                                        context: context,
                                        additionalState: context.state.detailedViewState,
                                        glucoseColor: glucoseColor
                                    )

                                    HStack {
                                        LiveActivityGlucoseDeltaLabelView(
                                            context: context,
                                            glucoseColor: glucoseColor
                                        )
                                        if !context.isStale, let direction = context.state.direction {
                                            Text(direction).font(.headline).foregroundStyle(glucoseColor)
                                        }
                                    }
                                }
                            case .currentGlucoseLarge:
                                LiveActivityBGLabelLargeView(
                                    context: context,
                                    glucoseColor: glucoseColor
                                )
                            case .currentGlucoseLargeUncolored:
                                LiveActivityBGLabelLargeView(
                                    context: context,
                                    glucoseColor: glucoseColor
                                )
                            case .currentGlucoseColored:
                                VStack {
                                    LiveActivityBGLabelView(
                                        context: context,
                                        additionalState: context.state.detailedViewState,
                                        glucoseColor: glucoseColor
                                    )

                                    HStack {
                                        LiveActivityGlucoseDeltaLabelView(
                                            context: context,
                                            glucoseColor: glucoseColor
                                        )
                                        if !context.isStale, let direction = context.state.direction {
                                            Text(direction).font(.headline).foregroundStyle(glucoseColor)
                                        }
                                    }
                                }
                            case .currentGlucoseWide,
                                 .currentGlucoseWideUncolored:
                                let wideColor: Color = glucoseColor
                                let wideFont: Font = isWatchOS ? .title : .largeTitle
                                let secondaryFont: Font = isWatchOS ? .title3 : .title2
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    LiveActivityBGLabelLargeView(
                                        context: context,
                                        glucoseColor: wideColor,
                                        glucoseFont: wideFont,
                                        arrowFont: secondaryFont
                                    )
                                    LiveActivityGlucoseDeltaLabelView(
                                        context: context,
                                        glucoseColor: .primary
                                    )
                                    .fontWeight(.bold)
                                    .font(secondaryFont)
                                }
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            case .iob:
                                LiveActivityIOBLabelView(context: context, additionalState: context.state.detailedViewState)
                            case .cob:
                                LiveActivityTBRLabelView(context: context)
                            case .updatedLabel:
                                LiveActivityUpdatedLabelView(context: context, isDetailedLayout: true)
                            case .totalDailyDose:
                                LiveActivityTotalDailyDoseView(
                                    context: context,
                                    additionalState: context.state.detailedViewState
                                )
                            case .empty:
                                Text("").frame(width: 50, height: 50)
                            case .wideContinuation:
                                EmptyView()
                            }

                            /// Check if the next item is also non-empty to determine if a divider should be shown
                            if index < widgetItems.count - 1 {
                                let currentItem = widgetItems[index]
                                let nextItem = widgetItems[index + 1]

                                if currentItem != .empty, nextItem != .empty {
                                    Divider()
                                        .foregroundStyle(.primary)
                                        .fontWeight(.bold)
                                        .frame(width: 10)
                                }
                            }
                        }
                    }
                    }
                }

                Rectangle().fill(precisionGold.opacity(0.45))
                    .frame(height: 1)
                    .accessibilityHidden(true)
                LiveActivityChartView(context: context, additionalState: context.state.detailedViewState)
                    .frame(maxWidth: .infinity)
                    // Fill the available height after the compact, single-line header.
                    // The host controls the final widget height; do not cap the plot at 78 pt.
                    .frame(minHeight: 0, idealHeight: 88, maxHeight: .infinity)
                    .layoutPriority(1)
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 4) {
                            if context.state.detailedViewState.isOverrideActive {
                                Text(context.state.detailedViewState.overrideName)
                                    .font(.footnote)
                                    .fontWeight(.bold)
                                    .foregroundStyle(.white)
                                    .padding(6)
                                    .background {
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(Color.purple.opacity(colorScheme == .dark ? 0.6 : 0.8))
                                    }
                            }
                            if context.state.detailedViewState.isTempTargetActive {
                                Text(context.state.detailedViewState.tempTargetName)
                                    .font(.footnote)
                                    .fontWeight(.bold)
                                    .foregroundStyle(.white)
                                    .padding(6)
                                    .background {
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(Color("LoopGreen").opacity(colorScheme == .dark ? 0.6 : 0.8))
                                    }
                            }
                        }
                    }

            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .addLiveActivityModifiers(isWatchOS: false, verticalPadding: 4)
        } else {
            let simpleViewStyle = context.state.simpleViewStyle

            Group {
                if context.state.isInitialState {
                    Text("Live Activity Expired. Open Trio to Refresh").minimumScaleFactor(0.01)
                } else {
                    VStack(spacing: 4) {
                        precisionHeader(font: simpleViewStyle.glucoseFont)
                        precisionBoostMessage
                        Rectangle().fill(precisionGold.opacity(0.6)).frame(height: 0.8).accessibilityHidden(true)
                        precisionMetricRail
                    }
                }
            }
            .addLiveActivityModifiers(isWatchOS: false, verticalPadding: simpleViewStyle.fontSize.verticalPadding)
        }
    }
}

// Expanded, minimal, compact view components
struct LiveActivityExpandedLeadingView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        LiveActivityBGAndTrendView(context: context, size: .expanded, glucoseColor: glucoseColor).font(.title2)
            .padding(.leading, 5)
    }
}

struct LiveActivityExpandedTrailingView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        LiveActivityGlucoseDeltaLabelView(context: context, glucoseColor: glucoseColor).font(.title2)
            .padding(.trailing, 5)
    }
}

struct LiveActivityExpandedBottomView: View {
    var context: ActivityViewContext<LiveActivityAttributes>

    var body: some View {
        if context.state.isInitialState {
            Text("Live Activity Expired. Open Trio to Refresh").minimumScaleFactor(0.01)
        } else {
            VStack(spacing: 4) {
                if let boost = context.state.boost {
                    LiveActivityBoostView(boost: boost, twoLinePrecision: true)
                }
                HStack(spacing: 8) {
                    HStack(spacing: 3) {
                        let value = NSDecimalNumber(decimal: context.state.detailedViewState.iob).doubleValue
                        let color = context.isStale ? Color.secondary : DarkFireLiveActivityPalette.iob(value)
                        Image(systemName: "syringe.fill").foregroundStyle(color).accessibilityHidden(true)
                        Text("IOB").foregroundStyle((context.state.decorativeTheme ?? .blackGold).neutral())
                        Text(value.formatted(.number.precision(.fractionLength(1...2))) + " U")
                            .foregroundStyle(color)
                            .strikethrough(context.isStale, pattern: .solid, color: .red.opacity(0.6))
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
                    Rectangle().fill((context.state.decorativeTheme ?? .blackGold).metal(0.92, 0.73, 0.30).opacity(0.55))
                        .frame(width: 0.7, height: 13).accessibilityHidden(true)
                    LiveActivityTBRLabelView(context: context, inline: true, compact: true)
                        .frame(maxWidth: .infinity)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                if context.state.useDetailedViewIOS {
                    LiveActivityChartView(context: context, additionalState: context.state.detailedViewState)
                        .addIsWatchOS()
                        .frame(height: 40)
                }
            }
        }
    }
}

struct LiveActivityExpandedCenterView: View {
    var context: ActivityViewContext<LiveActivityAttributes>

    var body: some View {
        LiveActivityUpdatedLabelView(context: context, isDetailedLayout: false)
            .font(Font.caption)
            .foregroundStyle(Color.secondary)
            .addIsWatchOS()
    }
}

struct LiveActivityCompactLeadingView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        LiveActivityBGAndTrendView(context: context, size: .compact, glucoseColor: glucoseColor)
            .fontWeight(.semibold)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

struct LiveActivityCompactTrailingView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        LiveActivityGlucoseDeltaLabelView(context: context, glucoseColor: glucoseColor).padding(.trailing, 4)
            .fontWeight(.semibold)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

struct LiveActivityMinimalView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        let (label, characterCount) = bgAndTrend(context: context, size: .minimal, glucoseColor: glucoseColor)
        let adjustedLabel = label.padding(.leading, 5).padding(.trailing, 2)

        if characterCount < 4 {
            adjustedLabel.fontWidth(.condensed)
        } else if characterCount < 5 {
            adjustedLabel.fontWidth(.compressed)
        } else {
            adjustedLabel.fontWidth(.compressed)
        }
    }
}
