import Foundation
import SwiftUI

// Helper function to decide how to pick the glucose color
public func getDynamicGlucoseColor(
    glucoseValue: Decimal,
    highGlucoseColorValue: Decimal,
    lowGlucoseColorValue: Decimal,
    targetGlucose: Decimal,
    glucoseColorScheme: GlucoseColorScheme
) -> Color {
    // Only use calculateHueBasedGlucoseColor if the setting is enabled in preferences
    if glucoseColorScheme == .dynamicColor {
        return calculateHueBasedGlucoseColor(
            glucoseValue: glucoseValue,
            highGlucose: highGlucoseColorValue,
            lowGlucose: lowGlucoseColorValue,
            targetGlucose: targetGlucose
        )
    }
    // Otherwise, use the static colors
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
public func calculateHueBasedGlucoseColor(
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

// Discrete band colors sampled from the dynamic gradient above
public extension Color {
    static let dynamicRed = Color(hue: 0.0 / 360.0, saturation: 0.6, brightness: 0.9)
    static let dynamicOrange = Color(hue: 30.0 / 360.0, saturation: 0.6, brightness: 0.9)
    static let dynamicGreen = Color(hue: 120.0 / 360.0, saturation: 0.6, brightness: 0.9)
    static let dynamicTeal = Color(hue: 165.0 / 360.0, saturation: 0.6, brightness: 0.9)
    static let dynamicBlue = Color(hue: 200.0 / 360.0, saturation: 0.6, brightness: 0.9)
    static let dynamicIndigo = Color(hue: 235.0 / 360.0, saturation: 0.6, brightness: 0.9)
    static let dynamicPurple = Color(hue: 270.0 / 360.0, saturation: 0.6, brightness: 0.9)

    // Colors used when the Static Glucose Color Scheme is selected
    static let staticLow = Color.dynamicRed
    static let staticInRange = Color.dynamicGreen
    static let staticHigh = Color.dynamicPurple
}

func complicationRingStops(
    highGlucoseColorValue: Decimal,
    lowGlucoseColorValue: Decimal,
    targetGlucose: Decimal,
    glucoseColorScheme: GlucoseColorScheme
) -> [ComplicationRingStop] {
    let range = WatchComplicationDefaults.gaugeRangeMgdl
    let span = range.upperBound - range.lowerBound
    func location(of glucose: Decimal) -> Double {
        min(max((Double(truncating: glucose as NSNumber) - range.lowerBound) / span, 0), 1)
    }
    func colorHex(at glucose: Decimal) -> String {
        getDynamicGlucoseColor(
            glucoseValue: glucose,
            highGlucoseColorValue: highGlucoseColorValue,
            lowGlucoseColorValue: lowGlucoseColorValue,
            targetGlucose: targetGlucose,
            glucoseColorScheme: glucoseColorScheme
        ).toHexString()
    }

    if glucoseColorScheme == .staticColor {
        let low = colorHex(at: lowGlucoseColorValue)
        let inRange = colorHex(at: (lowGlucoseColorValue + highGlucoseColorValue) / 2)
        let high = colorHex(at: highGlucoseColorValue)
        let lowEdge = location(of: lowGlucoseColorValue)
        let highEdge = location(of: highGlucoseColorValue)
        return [
            ComplicationRingStop(location: 0, colorHex: low),
            ComplicationRingStop(location: lowEdge, colorHex: low),
            ComplicationRingStop(location: lowEdge, colorHex: inRange),
            ComplicationRingStop(location: highEdge, colorHex: inRange),
            ComplicationRingStop(location: highEdge, colorHex: high),
            ComplicationRingStop(location: 1, colorHex: high)
        ]
    }

    let steps = 12
    return (0 ... steps).map { index in
        let fraction = Double(index) / Double(steps)
        let glucose = Decimal(range.lowerBound + fraction * span)
        return ComplicationRingStop(location: fraction, colorHex: colorHex(at: glucose))
    }
}

// V5 value palette, used only by the original Red dashboard and chart.
enum DarkFirePalette {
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

    static func iob(_ value: Double, readoutIn scheme: ColorScheme? = nil) -> Color {
        interpolate(value, stops: iobStops, readoutIn: scheme)
    }

    static func tbr(_ value: Double, readoutIn scheme: ColorScheme? = nil) -> Color {
        interpolate(value, stops: tbrStops, readoutIn: scheme)
    }

    private static func interpolate(
        _ value: Double,
        stops: [(Double, Double, Double, Double)],
        readoutIn scheme: ColorScheme? = nil
    ) -> Color {
        guard value.isFinite else { return .secondary }
        let x = min(stops[stops.count - 1].0, max(stops[0].0, value))
        for index in 1..<stops.count {
            let a = stops[index - 1]
            let b = stops[index]
            if x <= b.0 {
                let t = (x - a.0) / (b.0 - a.0)
                return readoutColor(
                    red: (a.1 + (b.1 - a.1) * t) / 255,
                    green: (a.2 + (b.2 - a.2) * t) / 255,
                    blue: (a.3 + (b.3 - a.3) * t) / 255,
                    scheme: scheme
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

    static func glucose(_ value: Double, readoutIn scheme: ColorScheme? = nil) -> Color {
        interpolate(value, stops: glucoseStops, readoutIn: scheme)
    }

    // Preserve V5 hues, adapting only numerical readouts for adequate
    // contrast against the burgundy or light backdrop.
    private static func readoutColor(red: Double, green: Double, blue: Double, scheme: ColorScheme?) -> Color {
        guard let scheme else { return Color(red: red, green: green, blue: blue) }
        let dark = scheme == .dark
        let backdrop = dark ? 0.045 : 0.88
        let end: Double = dark ? 1 : 0
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        for step in 0 ... 20 {
            let amount = Double(step) / 20
            let r = red + (end - red) * amount
            let g = green + (end - green) * amount
            let b = blue + (end - blue) * amount
            let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
            let ratio = (max(backdrop, luminance) + 0.05) / (min(backdrop, luminance) + 0.05)
            if ratio >= 4.5 {
                return Color(red: r, green: g, blue: b)
            }
        }
        return dark ? .white : .black
    }
}
