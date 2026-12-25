//
//  LiveActivity+Helper.swift
//  LiveActivityExtension
//
//  Created by Cengiz Deniz on 17.10.24.
//
import ActivityKit
import Charts
import SwiftUI
import WidgetKit

enum Size {
    case minimal
    case compact
    case expanded
}

enum GlucoseUnits: String, Equatable {
    case mgdL = "mg/dL"
    case mmolL = "mmol/L"

    static let exchangeRate: Decimal = 0.0555
}

enum GlucoseColorScheme: String, Equatable {
    case staticColor
    case dynamicColor
}

func rounded(_ value: Decimal, scale: Int, roundingMode: NSDecimalNumber.RoundingMode) -> Decimal {
    var result = Decimal()
    var toRound = value
    NSDecimalRound(&result, &toRound, scale, roundingMode)
    return result
}

extension Int {
    var asMmolL: Decimal {
        rounded(Decimal(self) * GlucoseUnits.exchangeRate, scale: 1, roundingMode: .plain)
    }
}

extension Decimal {
    var asMmolL: Decimal {
        rounded(self * GlucoseUnits.exchangeRate, scale: 1, roundingMode: .plain)
    }

    var asMgdL: Decimal {
        rounded(self / GlucoseUnits.exchangeRate, scale: 0, roundingMode: .plain)
    }
}

extension LiveActivityAttributes.ContentState {
    /// Color for the current glucose reading; reading, thresholds and target are all compared in mg/dL.
    var glucoseColor: Color {
        guard let glucose = glucose else { return .secondary }
        let hasStaticColorScheme = glucoseColorScheme == "staticColor"

        // TODO: workaround for now: set low value to 55, to have dynamic color shades between 55 and user-set low (approx. 70); same for high glucose
        let hardCodedLow = Decimal(55)
        let hardCodedHigh = Decimal(220)

        return Color.getDynamicGlucoseColor(
            glucoseValue: glucose,
            highGlucoseColorValue: hasStaticColorScheme ? highGlucose : hardCodedHigh,
            lowGlucoseColorValue: hasStaticColorScheme ? lowGlucose : hardCodedLow,
            targetGlucose: target,
            glucoseColorScheme: glucoseColorScheme
        )
    }
}

extension Color {
    // Static Glucose Color Scheme band colors — needs to be kept in sync with DynamicGlucoseColor.swift
    static let staticLow = Color(hue: 0.0 / 360.0, saturation: 0.6, brightness: 0.9)
    static let staticInRange = Color(hue: 120.0 / 360.0, saturation: 0.6, brightness: 0.9)
    static let staticHigh = Color(hue: 270.0 / 360.0, saturation: 0.6, brightness: 0.9)

    // Helper function to decide how to pick the glucose color
    static func getDynamicGlucoseColor(
        glucoseValue: Decimal,
        highGlucoseColorValue: Decimal,
        lowGlucoseColorValue: Decimal,
        targetGlucose: Decimal,
        glucoseColorScheme: String
    ) -> Color {
        return DarkFireLiveActivityPalette.glucose(NSDecimalNumber(decimal: glucoseValue).doubleValue)
    }

    // Dynamic color - Define the hue values for the key points
    // We'll shift color gradually one glucose point at a time
    // We'll shift through the rainbow colors of ROY-G-BIV from low to high
    // Start at red for lowGlucose, green for targetGlucose, and violet for highGlucose
    private static func calculateHueBasedGlucoseColor(
        glucoseValue: Decimal,
        highGlucose: Decimal,
        lowGlucose: Decimal,
        targetGlucose: Decimal
    ) -> Color {
        let redHue: CGFloat = 0.0 / 360.0 // 0 degrees
        let greenHue: CGFloat = 120.0 / 360.0 // 120 degrees
        let purpleHue: CGFloat = 270.0 / 360.0 // 270 degrees

        // Calculate the hue based on the bgLevel
        var hue: CGFloat
        if glucoseValue <= lowGlucose {
            hue = redHue
        } else if glucoseValue >= highGlucose {
            hue = purpleHue
        } else if glucoseValue <= targetGlucose {
            // Interpolate between red and green
            let ratio = CGFloat(truncating: (glucoseValue - lowGlucose) / (targetGlucose - lowGlucose) as NSNumber)

            hue = redHue + ratio * (greenHue - redHue)
        } else {
            // Interpolate between green and purple
            let ratio = CGFloat(truncating: (glucoseValue - targetGlucose) / (highGlucose - targetGlucose) as NSNumber)
            hue = greenHue + ratio * (purpleHue - greenHue)
        }
        // Return the color with full saturation and brightness
        let color = Color(hue: hue, saturation: 0.6, brightness: 0.9)
        return color
    }
}

func bgAndTrend(
    context: ActivityViewContext<LiveActivityAttributes>,
    size: Size,
    glucoseColor: Color
) -> (some View, Int) {
    let hasStaticColorScheme = context.state.glucoseColorScheme == "staticColor"

    var characters = 0

    let bgText = context.state.bg
    characters += bgText.count

    // narrow mode is for the minimal dynamic island view
    // there is not enough space to show all three arrow there
    // and everything has to be squeezed together to some degree
    // only display the first arrow character and make it red in case there were more characters
    var directionText: String?
    if let direction = context.state.direction, !direction.isEmpty {
        if size == .compact || size == .minimal {
            directionText = String(direction[direction.startIndex ... direction.startIndex])
        } else {
            directionText = direction
        }

        characters += directionText!.count
    }

    let spacing: CGFloat
    switch size {
    case .minimal: spacing = -1
    case .compact: spacing = 0
    case .expanded: spacing = 3
    }

    let stack = HStack(spacing: spacing) {
        Text(bgText)
            .foregroundStyle(context.isStale ? Color.secondary : glucoseColor)
            .strikethrough(context.isStale, pattern: .solid, color: .red.opacity(0.6))
        if let direction = directionText {
            let text = Text(direction)
            switch size {
            case .minimal:
                let scaledText = text.scaleEffect(x: 0.7, y: 0.7, anchor: .leading)
                scaledText.foregroundStyle(context.isStale ? Color.secondary : glucoseColor)

            case .compact:
                text.scaleEffect(x: 0.8, y: 0.8, anchor: .leading).padding(.trailing, -3)

            case .expanded:
                text.scaleEffect(x: 0.7, y: 0.7, anchor: .leading).padding(.trailing, -5)
            }
        }
    }.foregroundStyle(context.isStale ? Color.secondary : glucoseColor)
        .strikethrough(context.isStale, pattern: .solid, color: .red.opacity(0.6))

    return (stack, characters)
}

private struct LiveActivityWatchOS: EnvironmentKey {
    // Value to add support for older iOS version (17 and lower) in order to keep using the ActivityFamily class
    static let defaultValue = false
}

public extension EnvironmentValues {
    var isWatchOS: Bool {
        get { self[LiveActivityWatchOS.self] }
        set { self[LiveActivityWatchOS.self] = newValue }
    }
}

@available(iOS 18, *) struct LiveActivityWatchOSModifier: ViewModifier {
    @Environment(\.activityFamily) var activityFamily

    func body(content: Content) -> some View {
        content.environment(\.isWatchOS, activityFamily == .small)
    }
}

extension View {
    @ViewBuilder func addIsWatchOS() -> some View {
        if #available(iOS 18, *) {
            modifier(LiveActivityWatchOSModifier())
        } else {
            self
        }
    }

    @ViewBuilder func addLiveActivityModifiers(isWatchOS: Bool, verticalPadding: CGFloat? = nil) -> some View {
        modifier(LiveActivityModifiers(isWatchOS: isWatchOS, verticalPadding: verticalPadding))
    }
}

struct LiveActivityModifiers: ViewModifier {
    let isWatchOS: Bool
    var verticalPadding: CGFloat? = nil

    func body(content: Content) -> some View {
        let defaultPadding: CGFloat = isWatchOS ? 10 : 14
        content
            .padding(.horizontal, defaultPadding)
            .padding(.vertical, verticalPadding ?? defaultPadding)
            .frame(minHeight: 0, maxHeight: .infinity)
            .privacySensitive()
            // Semantic BackgroundStyle and Color values work here. They adapt to the given interface style (light mode, dark
            // mode)
            // Semantic UIColors do NOT (as of iOS 17.1.1). Like UIColor.systemBackgroundColor (it does not adapt to changes of
            // the interface style)
            // The colorScheme environment variable does work here, but BackgroundStyle gives us this functionality for free
            .foregroundStyle(Color.primary)
            .environment(\.colorScheme, .dark)
            .background {
                if isWatchOS {
                    Rectangle().fill(BackgroundStyle.background)
                } else {
                    DarkFireLiveActivityBackground()
                }
            }
            .activityBackgroundTint(isWatchOS ? .black : Color.clear)
    }
}

// MARK: - Dark Fire V4 Palette

enum DarkFireLiveActivityPalette {
    private static let iobStops: [(Double, Double, Double, Double)] = [
        (-1.5, 220, 0, 0),
        (-0.5, 220, 0, 0),
        (-0.3, 255, 55, 45),
        (-0.1, 255, 145, 135),
        (0, 181, 233, 255),
        (1, 130, 202, 255),
        (2, 66, 181, 255),
        (3, 45, 130, 250),
        (4, 34, 101, 245),
        (5, 25, 57, 183)
    ]

    private static let tbrStops: [(Double, Double, Double, Double)] = [
        (0, 181, 233, 255),
        (1, 66, 181, 255),
        (2, 34, 101, 245),
        (3.5, 25, 57, 183)
    ]

    static func iob(_ value: Double) -> Color {
        interpolate(value, stops: iobStops)
    }

    static func tbr(_ value: Double) -> Color {
        interpolate(value, stops: tbrStops)
    }

    private static func interpolate(
        _ value: Double,
        stops: [(Double, Double, Double, Double)]
    ) -> Color {
        guard value.isFinite else { return .secondary }
        let x = min(stops[stops.count - 1].0, max(stops[0].0, value))
        for index in 1..<stops.count {
            let a = stops[index - 1]
            let b = stops[index]
            if x <= b.0 {
                let t = (x - a.0) / (b.0 - a.0)
                return Color(
                    red: (a.1 + (b.1 - a.1) * t) / 255,
                    green: (a.2 + (b.2 - a.2) * t) / 255,
                    blue: (a.3 + (b.3 - a.3) * t) / 255
                )
            }
        }
        return .secondary
    }

    private static let glucoseStops: [(Double, Double, Double, Double)] = [
        (40, 255, 0, 0),
        (50, 255, 35, 15),
        (54, 255, 55, 20),
        (60, 255, 95, 0),
        (65, 255, 135, 0),
        (70, 255, 174, 35),
        (80, 190, 205, 40),
        (90, 65, 215, 65),
        (120, 85, 225, 75),
        (150, 170, 215, 30),
        (180, 255, 190, 0),
        (250, 255, 100, 0),
        (300, 255, 40, 20),
        (400, 220, 20, 20)
    ]

    static func glucose(_ value: Double) -> Color {
        guard value.isFinite else { return .secondary }

        let x = min(400.0, max(40.0, value))

        for index in 1..<glucoseStops.count {
            let a = glucoseStops[index - 1]
            let b = glucoseStops[index]

            if x <= b.0 {
                let t = (x - a.0) / (b.0 - a.0)

                return Color(
                    red: (a.1 + (b.1 - a.1) * t) / 255,
                    green: (a.2 + (b.2 - a.2) * t) / 255,
                    blue: (a.3 + (b.3 - a.3) * t) / 255
                )
            }
        }

        return Color(red: 220.0 / 255, green: 20.0 / 255, blue: 20.0 / 255)
    }
}

// MARK: - Dark Fire V4 Live Activity Background

// Static V15 molten-metal border for the system Live Activity viewport.
// System corner clipping, foreground semantics and ActivityKit payload remain intact.
struct DarkFireLiveActivityBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return ZStack {
            shape.fill(Color.black)
            if !reduceTransparency && contrast != .increased {
                shape.fill(
                    LinearGradient(colors: [
                        Color(red: 0.085, green: 0.032, blue: 0.013), .black,
                        Color(red: 0.025, green: 0.009, blue: 0.004)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                // Shallow, irregular lava filaments stay at the edges, below all data.
                Canvas { context, size in
                    let w = size.width, h = size.height
                    let colors: [Color] = [
                        Color(red: 0.42, green: 0.028, blue: 0.003),
                        Color(red: 0.87, green: 0.10, blue: 0.003),
                        Color(red: 1.0, green: 0.35, blue: 0.015),
                        Color(red: 1.0, green: 0.58, blue: 0.08)
                    ]
                    for band in 0..<4 {
                        let shift = CGFloat(band) * 2.4
                        var p = Path()
                        p.move(to: CGPoint(x: -8, y: 4 + shift))
                        p.addCurve(to: CGPoint(x: w * 0.50, y: 5 + shift),
                                   control1: CGPoint(x: w * 0.13, y: 24 - shift),
                                   control2: CGPoint(x: w * 0.34, y: -7 + shift))
                        p.addCurve(to: CGPoint(x: w + 8, y: 6 + shift),
                                   control1: CGPoint(x: w * 0.73, y: 12 - shift),
                                   control2: CGPoint(x: w * 0.82, y: -3 + shift))
                        p.move(to: CGPoint(x: -8, y: h - 4 - shift))
                        p.addCurve(to: CGPoint(x: w + 8, y: h - 6 - shift),
                                   control1: CGPoint(x: w * 0.35, y: h - 18 + shift),
                                   control2: CGPoint(x: w * 0.65, y: h + 4 - shift))
                        context.stroke(p, with: .color(colors[band].opacity(0.65)), lineWidth: 0.75)
                    }
                }
                .clipShape(shape)
                shape.strokeBorder(
                    LinearGradient(colors: [.orange.opacity(0.8), .red.opacity(0.55), .orange.opacity(0.65)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1.2
                )
            } else {
                shape.strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
