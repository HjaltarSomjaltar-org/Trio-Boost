import ActivityKit
import Foundation
import SwiftUI
import UIKit

struct LiveActivityAttributes: ActivityAttributes {
    enum LiveActivityItem: String, Hashable, Codable, Equatable {
        case currentGlucoseLarge
        case currentGlucoseLargeUncolored
        case currentGlucose
        case currentGlucoseColored
        case currentGlucoseWide
        case currentGlucoseWideUncolored
        case iob
        case cob
        case updatedLabel
        case totalDailyDose
        case empty
        case wideContinuation

        static let defaultItems: [Self] = [.currentGlucoseLarge, .iob, .cob, .updatedLabel]
    }

    struct SimpleViewStyle: Codable, Hashable {
        let fontSize: LiveActivityFontSize

        static let `default` = SimpleViewStyle(fontSize: .large)
    }

    struct ContentState: Codable, Hashable {
        let unit: String
        let bg: String
        /// Latest glucose reading in mg/dL; nil when no reading is shown.
        let glucose: Decimal?
        let direction: String?
        let change: String
        let date: Date?
        let highGlucose: Decimal
        let lowGlucose: Decimal
        let target: Decimal
        let glucoseColorScheme: String
        let useDetailedViewIOS: Bool
        let useDetailedViewWatchOS: Bool
        let simpleViewStyle: SimpleViewStyle
        let detailedViewState: ContentAdditionalState

        /// true for the first state that is set on the activity
        let isInitialState: Bool

        /// The Boost phase and dose when Boost is active; nil otherwise.
        var boost: BoostLine?

        // Optional for decoding activities created before the metal finish setting.
        var decorativeTheme: BGTPMetalTheme? = nil

        // Read-only actual pump temp-basal snapshot, not an algorithm recommendation.
        var precisionTempBasalRate: Double? = nil
        var precisionTempBasalEndsAt: Date? = nil
        var precisionManualTempBasal: Bool? = nil
    }

    /// Boost's meal phase and dose, as the AAPS Boost meal widget words them.
    struct BoostLine: Codable, Hashable {
        let phase: String
        /// The meal state (IDLE to RECOVERING) that colours the phase; nil while Boost is off.
        let mealState: String?
        let dose: String
        let doseTone: BoostDoseTone
    }

    struct ContentAdditionalState: Codable, Hashable {
        let chart: [ChartItem]
        let rotationDegrees: Double
        let cob: Decimal
        let iob: Decimal
        let tdd: Decimal
        let isOverrideActive: Bool
        let overrideName: String
        let overrideDate: Date
        let overrideDuration: Decimal
        let overrideTarget: Decimal
        let isTempTargetActive: Bool
        let tempTargetName: String
        let tempTargetDate: Date
        let tempTargetDuration: Decimal
        let tempTargetTarget: Decimal
        let widgetItems: [LiveActivityItem]
        let minForecast: [Int]
        let maxForecast: [Int]
        let forecastLines: [ForecastLine]
        let forecastDisplayType: String
    }

    struct ChartItem: Codable, Hashable {
        let value: Decimal
        let date: Date
    }

    struct ForecastLine: Codable, Hashable {
        let type: String
        let values: [Int]
    }

    let startDate: Date
}

/// The dose line's colour: amber when a limit held the dose back, blue when Boost raised it.
enum BoostDoseTone: String, Codable {
    case plain
    case limited
    case raised
}

/** Decorative metal finishes only. Clinical color scales must never use this palette. */
enum BGTPMetalTheme: String, CaseIterable, Codable, Hashable, Identifiable {
    case blackGold, platinumGraphite, titaniumIce, silverChampagne

    static let preferenceKey = "bgtpMetalTheme"
    static var saved: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: preferenceKey) ?? "") ?? .blackGold
    }
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .blackGold: return "Black Gold Titanium Precision"
        case .platinumGraphite: return "Platinum / Graphite"
        case .titaniumIce: return "Titanium / Ice"
        case .silverChampagne: return "Silver / Champagne"
        }
    }

    /// Retain the original highlight/shadow hierarchy for every machined surface.
    func metal(_ r: Double, _ g: Double, _ b: Double) -> Color {
        guard self != .blackGold else { return Color(red: r, green: g, blue: b) }
        let v = min(1, 0.30 * r + 0.59 * g + 0.11 * b)
        switch self {
        case .blackGold: return Color(red: r, green: g, blue: b)
        case .platinumGraphite: return Color(red: v, green: min(1, v * 1.015), blue: min(1, v * 1.035))
        case .titaniumIce: return Color(red: v * 0.89, green: min(1, v * 1.055), blue: min(1, v * 1.15))
        case .silverChampagne: return Color(red: min(1, v * 1.07), green: min(1, v * 1.04), blue: v * 0.97)
        }
    }

    var accent: Color {
        let finish = self
        return Color(uiColor: UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark
                ? finish.metal(0.92, 0.73, 0.30)
                : finish.metal(0.52, 0.31, 0.04))
        })
    }

    func neutral(muted: Bool = false) -> Color {
        let rgb: (Double, Double, Double)
        switch (self, muted) {
        case (.blackGold, false), (.silverChampagne, false): rgb = (243, 226, 184)
        case (.blackGold, true), (.silverChampagne, true): rgb = (196, 184, 157)
        case (.platinumGraphite, false): rgb = (232, 236, 241)
        case (.platinumGraphite, true): rgb = (176, 184, 194)
        case (.titaniumIce, false): rgb = (215, 239, 251)
        case (.titaniumIce, true): rgb = (160, 191, 209)
        }
        let r = rgb.0 / 255, g = rgb.1 / 255, b = rgb.2 / 255
        return Color(uiColor: UIColor { traits in
            guard traits.userInterfaceStyle == .dark, traits.accessibilityContrast != .high else {
                return (muted ? UIColor.secondaryLabel : UIColor.label).resolvedColor(with: traits)
            }
            return UIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: 1)
        })
    }
}

private struct BGTPMetalThemeKey: EnvironmentKey {
    static let defaultValue = BGTPMetalTheme.blackGold
}

extension EnvironmentValues {
    var bgtpMetalTheme: BGTPMetalTheme {
        get { self[BGTPMetalThemeKey.self] }
        set { self[BGTPMetalThemeKey.self] = newValue }
    }
}
