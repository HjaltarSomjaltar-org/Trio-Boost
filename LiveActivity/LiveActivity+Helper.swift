//
//  LiveActivity+Helper.swift
//  LiveActivityExtension
//
//  Created by Cengiz Deniz on 17.10.24.
//
import ActivityKit
import Charts
import SwiftUI
import UIKit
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
        let hasStaticColorScheme = glucoseColorScheme == "staticColor"
        if !hasStaticColorScheme, let glucose {
            return Color.redObsidianGlucose(glucose, readout: true)
        }

        // TODO: workaround for now: set low value to 55, to have dynamic color shades between 55 and user-set low (approx. 70); same for high glucose
        let hardCodedLow = Decimal(55)
        let hardCodedHigh = Decimal(220)

        return Color.getDynamicGlucoseColor(
            glucoseValue: glucose ?? 100,
            highGlucoseColorValue: hasStaticColorScheme ? highGlucose : hardCodedHigh,
            lowGlucoseColorValue: hasStaticColorScheme ? lowGlucose : hardCodedLow,
            targetGlucose: target,
            glucoseColorScheme: glucoseColorScheme
        )
    }
}

extension Color {
    private static let redObsidianStops: [(Double, Double, Double, Double)] = [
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


    /// Same V5 display ramp as the Home dashboard, independently compiled by the widget target.
    static func redObsidianGlucose(_ value: Decimal, readout: Bool = false) -> Color {
        let x = Double(truncating: value as NSNumber)
        guard x.isFinite else { return .secondary }
        let stops = redObsidianStops
        let clamped = min(stops[stops.count - 1].0, max(stops[0].0, x))
        for index in 1..<stops.count {
            let a = stops[index - 1]
            let b = stops[index]
            if clamped <= b.0 {
                let t = (clamped - a.0) / (b.0 - a.0)
                let r = (a.1 + (b.1 - a.1) * t) / 255
                let g = (a.2 + (b.2 - a.2) * t) / 255
                let blue = (a.3 + (b.3 - a.3) * t) / 255
                if !readout {
                    return Color(red: r, green: g, blue: blue)
                }
                // Restore legibility on either the dark obsidian or native light surface.
                return Color(uiColor: UIColor { traits in
                    let dark = traits.userInterfaceStyle == .dark
                    let backdrop = dark ? 0.045 : 0.88
                    let end: Double = dark ? 1 : 0
                    func linear(_ channel: Double) -> Double {
                        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
                    }
                    for step in 0...20 {
                        let amount = Double(step) / 20
                        let rr = r + (end - r) * amount
                        let gg = g + (end - g) * amount
                        let bb = blue + (end - blue) * amount
                        let luminance = 0.2126 * linear(rr) + 0.7152 * linear(gg) + 0.0722 * linear(bb)
                        let ratio = (max(backdrop, luminance) + 0.05) / (min(backdrop, luminance) + 0.05)
                        if ratio >= 4.5 {
                            return UIColor(red: CGFloat(rr), green: CGFloat(gg), blue: CGFloat(bb), alpha: 1)
                        }
                    }
                    return dark ? .white : .black
                })
            }
        }
        return .secondary
    }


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
        // Only use calculateHueBasedGlucoseColor if the setting is enabled in preferences
        if glucoseColorScheme == "dynamicColor" {
            return calculateHueBasedGlucoseColor(
                glucoseValue: glucoseValue,
                highGlucose: highGlucoseColorValue,
                lowGlucose: lowGlucoseColorValue,
                targetGlucose: targetGlucose
            )
        }
        // Otherwise, use static colors
        else {
            if glucoseValue >= highGlucoseColorValue {
                return Color.staticHigh
            } else if glucoseValue <= lowGlucoseColorValue {
                return Color.staticLow
            } else {
                return Color.staticInRange
            }
        }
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
    if let direction = context.state.direction {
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
            .foregroundStyle(hasStaticColorScheme ? .primary : glucoseColor)
            .strikethrough(context.isStale, pattern: .solid, color: .red.opacity(0.6))
        if let direction = directionText {
            let text = Text(direction)
            switch size {
            case .minimal:
                let scaledText = text.scaleEffect(x: 0.7, y: 0.7, anchor: .leading)
                scaledText.foregroundStyle(hasStaticColorScheme ? .primary : glucoseColor)

            case .compact:
                text.scaleEffect(x: 0.8, y: 0.8, anchor: .leading).padding(.trailing, -3)

            case .expanded:
                text.scaleEffect(x: 0.7, y: 0.7, anchor: .leading).padding(.trailing, -5)
            }
        }
    }.foregroundStyle(hasStaticColorScheme ? .primary : glucoseColor)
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
        (5, 25, 57, 183),
        (7.3, 25, 42, 165),
        (9.6, 20, 27, 135)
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
        interpolate(value, stops: tbrStops, preserveV5Dark: true)
    }

    private static func interpolate(
        _ value: Double,
        stops: [(Double, Double, Double, Double)],
        preserveV5Dark: Bool = false
    ) -> Color {
        guard value.isFinite else { return .secondary }
        let x = min(stops[stops.count - 1].0, max(stops[0].0, value))
        for index in 1..<stops.count {
            let a = stops[index - 1]
            let b = stops[index]
            if x <= b.0 {
                let t = (x - a.0) / (b.0 - a.0)
                let r = (a.1 + (b.1 - a.1) * t) / 255
                let g = (a.2 + (b.2 - a.2) * t) / 255
                let blue = (a.3 + (b.3 - a.3) * t) / 255
                return Color(uiColor: UIColor { traits in
                    let dark = traits.userInterfaceStyle == .dark
                    if preserveV5Dark && dark && traits.accessibilityContrast != .high {
                        return UIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(blue), alpha: 1)
                    }
                    let backdrop = dark ? 0.045 : 0.88
                    let end: Double = dark ? 1 : 0
                    func linear(_ channel: Double) -> Double {
                        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
                    }
                    for step in 0...20 {
                        let amount = Double(step) / 20
                        let rr = r + (end - r) * amount
                        let gg = g + (end - g) * amount
                        let bb = blue + (end - blue) * amount
                        let luminance = 0.2126 * linear(rr) + 0.7152 * linear(gg) + 0.0722 * linear(bb)
                        let ratio = (max(backdrop, luminance) + 0.05) / (min(backdrop, luminance) + 0.05)
                        if ratio >= 4.5 {
                            return UIColor(red: CGFloat(rr), green: CGFloat(gg), blue: CGFloat(bb), alpha: 1)
                        }
                    }
                    return dark ? .white : .black
                })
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

private struct PrecisionActivityBezel: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 0, r.height > 0 else { return Path() }
        let c = min(12, min(r.width, r.height) / 2)
        var path = Path()
        path.addLines([
            CGPoint(x: r.minX + c, y: r.minY),
            CGPoint(x: r.maxX - c, y: r.minY), CGPoint(x: r.maxX, y: r.minY+c),
            CGPoint(x: r.maxX, y: r.maxY-c), CGPoint(x: r.maxX-c, y: r.maxY),
            CGPoint(x: r.minX+c, y: r.maxY), CGPoint(x: r.minX, y: r.maxY-c),
            CGPoint(x: r.minX, y: r.minY+c)
        ])
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> Self {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// Static fine gold grain, clipped exclusively to the decorative lock-screen rim.
private struct PrecisionActivityBrushedGold: View {
    var body: some View {
        Canvas { context, size in
            let slope = size.width * 0.075
            let count = Int((size.height + slope) / 0.85)
            for index in 0...max(0, count) {
                let y = CGFloat(index) * 0.85 - slope
                let variation = Double((index * 37 + 13) % 97) / 96
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: size.width, y: y + slope))
                context.stroke(line,
                               with: .color((index.isMultiple(of: 3) ? Color.black : Color.white).opacity(0.07 + variation * 0.19)),
                               lineWidth: 0.48)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct PrecisionActivityFasteners: View {
    private let light = Color(red: 0.92, green: 0.77, blue: 0.43)

    var body: some View {
        GeometryReader { geo in
            ForEach(0..<4) { i in
                Circle().fill(light)
                    .overlay {
                        Capsule().fill(Color.black.opacity(0.75))
                            .frame(width: 3.2, height: 0.7)
                            .rotationEffect(.degrees(-40))
                    }
                    .frame(width: 5, height: 5)
                    .position(x: i.isMultiple(of: 2) ? 10 : geo.size.width - 10,
                              y: i < 2 ? 10 : geo.size.height - 10)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct LiveActivityModifiers: ViewModifier {
    let isWatchOS: Bool
    var verticalPadding: CGFloat? = nil
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var blackGoldActivityBackground: Color {
        Color.black
    }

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
            .background(BackgroundStyle.background.opacity(isWatchOS ? 1 : (colorScheme == .dark ? 0 : 0.4)))
            .background {
                if !isWatchOS && colorScheme == .dark && !reduceTransparency && contrast != .increased {
                    PrecisionActivityBezel()
                        .fill(LinearGradient(colors: [Color(white: 0.07), .black, Color(white: 0.06)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            .overlay {
                if !isWatchOS && colorScheme == .dark {
                    let shape = PrecisionActivityBezel()
                    ZStack {
                        shape.strokeBorder(
                            LinearGradient(colors: [
                                Color(red: 0.52, green: 0.34, blue: 0.12),
                                Color(red: 0.91, green: 0.73, blue: 0.31),
                                Color(red: 0.48, green: 0.31, blue: 0.11),
                                Color(red: 0.97, green: 0.88, blue: 0.59)
                            ], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 4.2
                        )
                        if contrast != .increased && !reduceTransparency {
                            PrecisionActivityBrushedGold()
                                .mask { shape.strokeBorder(Color.white, lineWidth: 4.2) }
                        }
                        shape.inset(by: 2.6).strokeBorder(
                            Color(red: 0.97, green: 0.88, blue: 0.59).opacity(0.72), lineWidth: 0.65
                        )
                        shape.inset(by: 3.5).strokeBorder(Color.black.opacity(0.8), lineWidth: 0.5)
                        shape.strokeBorder(
                            LinearGradient(stops: [
                                .init(color: Color(red: 0.62, green: 0.45, blue: 0.19), location: 0),
                                .init(color: Color(red: 0.99, green: 0.92, blue: 0.71), location: 0.22),
                                .init(color: Color(red: 0.59, green: 0.42, blue: 0.17), location: 0.31),
                                .init(color: Color(red: 0.91, green: 0.73, blue: 0.35), location: 0.66),
                                .init(color: Color(red: 0.98, green: 0.9, blue: 0.66), location: 0.83),
                                .init(color: Color(red: 0.52, green: 0.34, blue: 0.12), location: 1)
                            ], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: contrast == .increased ? 1.7 : 0.9
                        )
                        PrecisionActivityFasteners()
                    }
                    .padding(2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .activityBackgroundTint(isWatchOS ? .black : (colorScheme == .dark ? blackGoldActivityBackground : .clear))
    }
}
