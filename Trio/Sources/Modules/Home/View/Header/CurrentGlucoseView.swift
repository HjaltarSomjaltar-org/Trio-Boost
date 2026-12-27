import CoreData
import LoopKit
import SwiftUI

struct CurrentGlucoseView: View {
    let timerDate: Date
    let units: GlucoseUnits
    let alarm: GlucoseAlarm?
    let lowGlucose: Decimal
    let highGlucose: Decimal
    let cgmAvailable: Bool
    var currentGlucoseTarget: Decimal
    let glucoseColorScheme: GlucoseColorScheme
    let glucose: [GlucoseStored] // This contains the last two glucose values, no matter if its manual or a cgm reading

    /// Drives the outer ring.
    var cgmProgress: DeviceLifecycleProgress?
    /// CGM status highlight, rendered verbatim.
    var cgmStatus: CgmDisplayState?
    /// Sensor expiration — fallback tag when `cgmStatus` is nil.
    var cgmSensorExpiresAt: Date?
    /// Wall-clock end of the warmup window. Drives the warmup countdown tag.
    var cgmWarmupEndsAt: Date?

    private var ringColor: Color {
        guard isReadingFresh, let value = glucose.last?.glucose else { return .secondary }
        if glucoseColorScheme == .dynamicColor {
            return glucoseColor(for: value)
        }
        // Static mode keeps its existing low/in-range/high mapping; stale stays neutral.
        return Trio.getDynamicGlucoseColor(
            glucoseValue: Decimal(value),
            highGlucoseColorValue: highGlucose,
            lowGlucoseColorValue: lowGlucose,
            targetGlucose: currentGlucoseTarget,
            glucoseColorScheme: glucoseColorScheme
        )
    }

    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        let triangleColor = ringColor

        if cgmAvailable {
            if let stale = stalenessState {
                // Compact error/transition state — same styles as the
                // empty-state "Add CGM" layout below, just colored by tier.
                VStack(alignment: .center, spacing: 12) {
                    HStack {
                        Image(systemName: stale.imageName)
                            .font(.body)
                            .imageScale(.large)
                            .foregroundStyle(stale.color)
                    }
                    HStack {
                        Text(stale.label)
                            .font(.caption).bold()
                            .foregroundStyle(stale.color)
                    }
                }.frame(alignment: .top)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(stale.label))
            } else {
                // Bobble renders at 0.9 to leave breathing room for the right
                // panel + pump view siblings; the compact and empty-state
                // branches above and below already fit at 1.0.
                bobbleAndTag(triangleColor: triangleColor)
            }
        } else {
            VStack(alignment: .center, spacing: 12) {
                HStack
                    {
                        // no cgm defined so display a generic CGM
                        Image(systemName: "sensor.tag.radiowaves.forward.fill").font(.body).imageScale(.large)
                    }
                HStack {
                    Text("Add CGM").font(.caption).bold()
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 100)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.frame(alignment: .top)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Add CGM"))
                .accessibilityAddTraits(.isButton)
        }
    }

    @ViewBuilder private func bobbleAndTag(triangleColor: Color) -> some View {
        VStack(spacing: 3) {
            HStack(alignment: .center, spacing: 4) {
                if let value = glucose.last?.glucose, isReadingFresh {
                    Text(value == 400 ? "HIGH" : Decimal(value).formatted(for: units))
                        .font(.system(size: 51, weight: .bold, design: .default))
                        .monospacedDigit()
                        .foregroundStyle(glucoseColor(for: value))
                        .lineLimit(1)
                        .minimumScaleFactor(0.48)
                        .layoutPriority(1)
                    VStack(spacing: 1) {
                        if let trend = precisionTrend {
                            Text(trend)
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(triangleColor)
                                .lineLimit(1)
                                .minimumScaleFactor(0.55)
                        }
                        Text(delta)
                            .font(.system(size: 16, weight: .semibold, design: .default))
                            .monospacedDigit()
                            .foregroundStyle(glucoseColorScheme == .dynamicColor ? glucoseColor(for: value) : .primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                } else {
                    Text("– –").font(.system(size: 39, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            if let date = glucose.last?.date, isReadingFresh {
                HStack(spacing: 4) {
                    Text(units.rawValue)
                    Spacer(minLength: 0)
                    Text(date.formattedTimeAgo())
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
            }
            // Lifecycle tag is fully *inside* the central panel. The upstream
            // bobble tag had negative bottom padding intended for a circle; it
            // pushed the countdown over the machined header edge.
            if timedSensorFraction != nil || (cgmProgress != nil && shouldShowLifecycle) || tagLabel != nil {
                HStack(spacing: 4) {
                    if let fraction = timedSensorFraction {
                        // Only the driver-reported timed lifecycle gets the
                        // ten-day gold-to-silver ruler; warmup stays separate.
                        Text("CGM")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                        PrecisionCGMLifecycleMeter(remainingFraction: fraction)
                    } else if let progress = cgmProgress, shouldShowLifecycle {
                        SensorLifecycleArcView(progress: progress.percentComplete,
                                               progressState: progress.progressState,
                                               displayDiameter: 12)
                    }
                    if let tag = tagLabel {
                        if let icon = tag.icon {
                            Image(systemName: icon)
                                .foregroundStyle(tag.theme.textColor)
                        }
                        Text(tag.text)
                            .foregroundStyle(sensorTagColor(tag.theme))
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .layoutPriority(1)
                    }
                }
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .frame(height: 15)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(bobbleAccessibilityLabel))
    }

    private var precisionTrend: String? {
        switch glucose.last?.directionEnum {
        case .tripleUp: return "↑↑↑"
        case .doubleUp: return "↑↑"
        case .singleUp: return "↑"
        case .fortyFiveUp: return "↗"
        case .flat: return "→"
        case .fortyFiveDown: return "↘"
        case .singleDown: return "↓"
        case .doubleDown: return "↓↓"
        case .tripleDown: return "↓↓↓"
        default: return nil
        }
    }

    private var delta: String {
        guard glucose.count >= 2 else {
            return "--"
        }

        let lastGlucose = Decimal(glucose.last?.glucose ?? 0)
        let secondLastGlucose = Decimal(glucose.first?.glucose ?? 0)
        return (lastGlucose - secondLastGlucose).formattedDelta(for: units)
    }

    /// Spoken trend from the CGM direction arrow (which is otherwise image-only).
    private var trendDescription: String? {
        switch glucose.last?.directionEnum {
        case .doubleUp,
             .tripleUp:
            return String(localized: "rising quickly", comment: "Accessibility: glucose trend")
        case .singleUp:
            return String(localized: "rising", comment: "Accessibility: glucose trend")
        case .fortyFiveUp:
            return String(localized: "rising slowly", comment: "Accessibility: glucose trend")
        case .flat:
            return String(localized: "steady", comment: "Accessibility: glucose trend")
        case .fortyFiveDown:
            return String(localized: "falling slowly", comment: "Accessibility: glucose trend")
        case .singleDown:
            return String(localized: "falling", comment: "Accessibility: glucose trend")
        case .doubleDown,
             .tripleDown:
            return String(localized: "falling quickly", comment: "Accessibility: glucose trend")
        default:
            return nil
        }
    }

    /// Spoken range so the glucose value isn't conveyed by color alone.
    private func rangeDescription(for glucoseValue: Int16) -> String {
        let value = Decimal(glucoseValue)
        if value < lowGlucose {
            return String(localized: "below range", comment: "Accessibility: glucose range")
        }
        if value > highGlucose {
            return String(localized: "above range", comment: "Accessibility: glucose range")
        }
        return String(localized: "in range", comment: "Accessibility: glucose range")
    }

    /// One combined VoiceOver description for the bobble, e.g.
    /// "Glucose 79 mg/dL, in range, falling, delta -2, 1 minute ago".
    private var bobbleAccessibilityLabel: String {
        guard let glucoseValue = glucose.last?.glucose, let date = glucose.last?.date, isReadingFresh else {
            return String(localized: "Glucose unavailable", comment: "Accessibility: no fresh glucose")
        }
        let valueString = glucoseValue == 400
            ? String(localized: "high", comment: "Accessibility: glucose is at the top of the scale")
            : Decimal(glucoseValue).formatted(for: units)
        var parts = [String(localized: "Glucose", comment: "Accessibility: glucose label") + " \(valueString) \(units.rawValue)"]
        parts.append(rangeDescription(for: glucoseValue))
        if let trend = trendDescription { parts.append(trend) }
        if delta != "--" {
            parts.append(String(localized: "delta", comment: "Accessibility: glucose delta") + " \(delta)")
        }
        parts.append(date.formattedSpokenTimeAgo())
        // Fold in the sensor-lifecycle tag (warmup countdown, "expired", "stabilizing") so
        // it is spoken; the visual tag is a child that the ignore above would otherwise drop.
        if let tag = tagLabel, !tag.text.isEmpty {
            parts.append(tag.spoken)
        }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder private func bobbleContent() -> some View {
        HStack {
            if let glucoseValue = glucose.last?.glucose, isReadingFresh {
                let displayGlucose = Decimal(glucoseValue).formatted(for: units)
                Text(glucoseValue == 400 ? "HIGH" : displayGlucose)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.78)
                    .foregroundStyle(glucoseColor(for: glucoseValue))
            } else {
                Text("– –")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        if let date = glucose.last?.date, isReadingFresh {
            HStack {
                Group {
                    Text(date.formattedTimeAgo())
                    Text(delta)
                        .foregroundStyle(
                            glucoseColorScheme == .dynamicColor
                                ? (glucose.last.map { glucoseColor(for: $0.glucose) } ?? Color.secondary)
                                : (colorScheme == .dark ? Color.white.opacity(0.9) : Color.secondary)
                        )
                }
                .font(.callout).fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.9) : Color.secondary)
            }
            .frame(alignment: .top)
        }
    }

    /// Matches `APSManager`'s loop-input freshness gate — readings older than
    /// 12 minutes (one missed CGM transmission on a 5-min schedule) get
    /// masked to dashes. Handles warmup + sensor failure naturally: no
    /// fresh data → no number on the bobble.
    private var isReadingFresh: Bool {
        guard let date = glucose.last?.date else { return false }
        return Date().timeIntervalSince(date) < 12 * 60
    }

    private var trendCutouts: Int {
        switch glucose.last?.directionEnum {
        case .doubleDown,
             .doubleUp: 1
        case .tripleDown,
             .tripleUp: 2
        default: 0
        }
    }

    /// Error/transition states (sensor expired, sensor failure, signal loss,
    /// stabilizing, etc.) collapse the bobble to a compact symbol-over-label
    /// view — the bobble's purpose is to show glucose, so a fresh-reading-less
    /// bobble with arc + dashes obscures rather than informs. Warmup is the
    /// exception: it's a short, expected lifecycle phase and the arc + tag
    /// countdown carry useful info, so the bobble stays.
    private var stalenessState: (imageName: String, label: String, color: Color)? {
        guard !isReadingFresh,
              !isInWarmup,
              let status = cgmStatus,
              !status.imageName.isEmpty
        else { return nil }
        let color: Color
        switch status.status {
        case .critical: color = .loopRed
        case .warning: color = .orange
        case .normal: color = .secondary
        }
        // LibreLoop/G7 split labels with "\n" for their two-line native pills;
        // collapse to spaces so the compact label reads cleanly.
        let oneLine = status.localizedMessage.replacingOccurrences(of: "\n", with: " ")
        return (status.imageName, oneLine, color)
    }

    /// A status the user has to act on — sensor issue, signal loss, failure.
    /// Not gated by sensor age: it is the reason the readings stopped making
    /// sense, whether the sensor is on day two or day ten.
    private var statusDemandsAttention: Bool {
        guard let status = cgmStatus else { return false }
        return status.status != .normal
    }

    /// The approved ruler shows the last ten days, not a fictional
    /// universal session length. Longer sessions stay full gold until ten
    /// days remain. All text is from the actual driver-reported expiry.
    private var timedSensorFraction: Double? {
        guard !isInWarmup, !isStabilizing, let expiration = cgmSensorExpiresAt else { return nil }
        // Explicit bridge faults must not be crowded out by decoration.
        if cgmStatus?.alwaysShow == true && statusDemandsAttention { return nil }
        let seconds = expiration.timeIntervalSince(timerDate)
        guard seconds.isFinite else { return nil }
        return min(1, max(0, seconds / (10 * 24 * 60 * 60)))
    }

    private var shouldShowLifecycle: Bool {
        if cgmStatus?.alwaysShow == true { return true }
        if isInWarmup || isStabilizing { return true }
        if cgmSensorExpiresAt != nil { return true }
        return cgmProgress?.progressState != .normalCGM
    }

    private func sensorTagColor(_ theme: SensorStatusTagTheme) -> Color {
        // A normal countdown shares the metal color. Warning, critical and
        // transition states retain their existing semantic colors.
        if case .green = theme, let fraction = timedSensorFraction {
            return PrecisionCGMLifecycleMeter.metalColor(fraction, in: colorScheme)
        }
        return theme.textColor
    }

    /// Prefer structured bridge state; retain the string fallback for existing LoopKit managers.
    private var isInWarmup: Bool {
        if let isWarmingUp = cgmStatus?.isWarmingUp { return isWarmingUp }
        guard let message = cgmStatus?.localizedMessage else { return false }
        let lowered = message.lowercased()
        return lowered.contains("warming up") || lowered.contains("warmup")
    }

    private var isStabilizing: Bool {
        cgmStatus?.localizedMessage.lowercased().contains("stabilizing") ?? false
    }

    /// Warmup and stabilizing retain their own tags. Reported fault/status
    /// messages take priority over the ordinary timed countdown.
    private var tagLabel: (text: String, spoken: String, theme: SensorStatusTagTheme, icon: String?)? {
        if isInWarmup {
            if let endsAt = cgmWarmupEndsAt {
                let remaining = Duration.seconds(endsAt.timeIntervalSinceNow)
                return (
                    remaining.formattedTimeSpan(.largestTwoUnits),
                    remaining.formattedSpokenTimeSpan(.largestTwoUnits),
                    .orange,
                    "hourglass"
                )
            }
            return ("Warming up", "Warming up", .orange, "hourglass")
        }
        if isStabilizing {
            return ("Stabilizing", "Stabilizing", .orange, "hourglass")
        }
        if let status = cgmStatus, statusDemandsAttention || status.alwaysShow == true {
            // Preserve explicit sensor errors and warnings verbatim.
            let oneLine = status.localizedMessage.replacingOccurrences(of: "\n", with: " ")
            return (oneLine, oneLine, theme(for: status.status), nil)
        }
        guard shouldShowLifecycle else { return nil }
        if let expiresAt = cgmSensorExpiresAt {
            let seconds = expiresAt.timeIntervalSince(timerDate)
            guard seconds.isFinite else { return nil }
            if seconds <= 0 {
                let expired = String(localized: "Sensor expired")
                return (expired, expired, .red, nil)
            }
            let remaining = Duration.seconds(seconds)
            let theme: SensorStatusTagTheme
            switch cgmProgress?.progressState {
            case .critical: theme = .red
            case .warning: theme = .orange
            default: theme = .green
            }
            return (
                remaining.formattedTimeSpan(.largestTwoUnits),
                remaining.formattedSpokenTimeSpan(.largestTwoUnits),
                theme,
                nil
            )
        }
        if let status = cgmStatus {
            let oneLine = status.localizedMessage.replacingOccurrences(of: "\n", with: " ")
            return (oneLine, oneLine, theme(for: status.status), nil)
        }
        return nil
    }

    private func theme(for status: CgmDisplayStatus) -> SensorStatusTagTheme {
        switch status {
        case .critical: return .red
        case .warning: return .orange
        case .normal: return .secondary
        }
    }

    private func glucoseColor(for glucoseValue: Int16) -> Color {
        // TODO: workaround for now: set low value to 55, to have dynamic color shades between 55 and user-set low (approx. 70); same for high glucose
        let hardCodedLow = Decimal(55)
        let hardCodedHigh = Decimal(220)
        let isDynamicColorScheme = glucoseColorScheme == .dynamicColor
        if isDynamicColorScheme {
            return DarkFirePalette.glucose(Double(glucoseValue), readoutIn: colorScheme)
        }
        guard Decimal(glucoseValue) <= lowGlucose || Decimal(glucoseValue) >= highGlucose else {
            return Color.primary
        }
        return Trio.getDynamicGlucoseColor(
            glucoseValue: Decimal(glucoseValue),
            highGlucoseColorValue: isDynamicColorScheme ? hardCodedHigh : highGlucose,
            lowGlucoseColorValue: isDynamicColorScheme ? hardCodedLow : lowGlucose,
            targetGlucose: currentGlucoseTarget,
            glucoseColorScheme: glucoseColorScheme
        )
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()

        path.move(to: CGPoint(x: rect.midX, y: rect.minY + 15))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))

        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.midY + 10))

        path.closeSubpath()

        return path
    }
}

struct TrendShape: View {
    @Environment(\.colorScheme) var colorScheme

    let gradient: AngularGradient
    let color: Color
    var showArrow: Bool = true
    var cutouts: Int = 0

    var body: some View {
        HStack(alignment: .center) {
            ZStack {
                Group {
                    CircleShape(gradient: gradient)
                    if showArrow {
                        TriangleShape(color: color, cutouts: cutouts)
                    }
                }.shadow(color: Color.black.opacity(colorScheme == .dark ? 0.75 : 0.33), radius: colorScheme == .dark ? 5 : 3)
                CircleShape(gradient: gradient)
            }
        }
    }
}

struct CircleShape: View {
    @Environment(\.colorScheme) var colorScheme

    let gradient: AngularGradient

    var body: some View {
        Circle()
            .stroke(gradient, lineWidth: 5.5)
            .background(
                Circle().fill(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [BlackGoldChrome.smokedTop, BlackGoldChrome.smokedBottom]
                            : [Color(.systemBackground), Color(.secondarySystemBackground)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                )
            )
            .overlay {
                if colorScheme == .dark {
                    Circle()
                        .strokeBorder(gradient.opacity(0.58), lineWidth: 0.9)
                        .padding(7)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 130, height: 130)
    }
}

struct TriangleShape: View {
    @Environment(\.colorScheme) var colorScheme

    let color: Color
    var cutouts = 0

    var body: some View {
        Triangle().fill(color)
            .overlay { CutArrow(cutouts: cutouts).fill(colorScheme == .dark ? Color.bgDarkBlue : Color(.systemGray6)) }
            .frame(width: 35, height: 35)
            .rotationEffect(.degrees(90))
            .offset(x: 85)
    }
}

/// The one (double) or two (triple) smaller arrows laid on `Triangle`.
struct CutArrow: Shape {
    let cutouts: Int

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let x = rect.midX
        func hole(tip: CGFloat, base: CGFloat, halfWidth: CGFloat) {
            path.move(to: CGPoint(x: x, y: rect.minY + rect.height * tip))
            path.addLine(to: CGPoint(x: x + rect.width * halfWidth, y: rect.minY + rect.height * base))
            path.addLine(to: CGPoint(x: x - rect.width * halfWidth, y: rect.minY + rect.height * base))
            path.closeSubpath()
        }
        if cutouts == 1 {
            hole(tip: 21 / 35, base: 27.5 / 35, halfWidth: 5 / 35)
        } else if cutouts == 2 {
            hole(tip: 19.5 / 35, base: 23.5 / 35, halfWidth: 3.5 / 35)
            hole(tip: 25 / 35, base: 29.5 / 35, halfWidth: 5.5 / 35)
        }
        return path
    }
}
