//
//  GarminWatchState.swift
//  Trio
//
//  Created by Cengiz Deniz on 25.01.25.
//
import Foundation
import SwiftUI

// MARK: - Unified Garmin Watch State

/// Unified watch state structure for both Trio and SwissAlpine watchfaces.
/// Uses the SwissAlpine xDrip+ compatible data format.
/// Sent as an array where the first entry contains all extended data fields.
struct GarminWatchState: Hashable, Equatable, Sendable, Encodable {
    /// Timestamp of the enacted loop determination in milliseconds since Unix epoch
    /// Shows when the loop actually executed, used to indicate loop staleness
    var date: UInt64?

    /// Timestamp of the glucose reading in milliseconds since Unix epoch
    /// Used by watchface to determine glucose freshness for coloring logic
    var glucoseDate: UInt64?

    /// Sensor glucose value in raw mg/dL (no unit conversion applied)
    var sgv: Int16?

    /// Change in glucose since previous reading as an integer
    var delta: Int16?

    /// Glucose trend direction (e.g., "Flat", "FortyFiveUp", "SingleUp")
    var direction: String?

    /// Signal noise level (optional, typically not used)
    var noise: Double?

    /// Unit hint for the watchface ("mgdl" or "mmol")
    var units_hint: String?

    /// Insulin on board as a decimal value
    var iob: Double?

    /// Current temp basal rate in U/hr
    var tbr: Double?

    /// Carbs on board as a decimal value
    var cob: Double?

    /// Predicted eventual blood glucose
    var eventualBG: Int16?

    /// Current insulin sensitivity factor as an integer (only in first array entry)
    var isf: Int16?

    /// Scheduled, unadjusted Therapy ISF in raw mg/dL/U; BGTP color reference only.
    var therapyISF: Double?

    /// Sensitivity ratio
    var sensRatio: Double?

    // MARK: - Display Configuration Fields

    /// Primary attribute to display
    /// Options: "cob", "isf", or "sensRatio"
    var displayPrimaryAttributeChoice: String?

    /// secondary attribute to display
    /// Options: "tbr" or "eventualBG"
    var displaySecondaryAttributeChoice: String?

    /// Trio color scheme for BG curve currently used
    /// Options: "dynamic" or "static"
    var glucoseColorScheme: String?

    /// Scheduled Profile target currently active
    var targetGlucose: Int16?

    // Boost status for compatible watchfaces
    var boostPhase: String?
    var boostDose: String?
    var boostMealState: String?
    var boostDoseTone: String?
    var boostDate: UInt64?

    static func == (lhs: GarminWatchState, rhs: GarminWatchState) -> Bool {
        guard lhs.date == rhs.date &&
            lhs.glucoseDate == rhs.glucoseDate &&
            lhs.sgv == rhs.sgv &&
            lhs.delta == rhs.delta &&
            lhs.direction == rhs.direction &&
            lhs.noise == rhs.noise &&
            lhs.units_hint == rhs.units_hint &&
            lhs.iob == rhs.iob &&
            lhs.tbr == rhs.tbr &&
            lhs.cob == rhs.cob &&
            lhs.eventualBG == rhs.eventualBG &&
            lhs.isf == rhs.isf &&
            lhs.therapyISF == rhs.therapyISF &&
            lhs.sensRatio == rhs.sensRatio &&
            lhs.displayPrimaryAttributeChoice == rhs.displayPrimaryAttributeChoice &&
            lhs.displaySecondaryAttributeChoice == rhs.displaySecondaryAttributeChoice &&
            lhs.glucoseColorScheme == rhs.glucoseColorScheme &&
            lhs.targetGlucose == rhs.targetGlucose else { return false }
        return lhs.boostPhase == rhs.boostPhase &&
            lhs.boostDose == rhs.boostDose &&
            lhs.boostMealState == rhs.boostMealState &&
            lhs.boostDoseTone == rhs.boostDoseTone &&
            lhs.boostDate == rhs.boostDate
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(date)
        hasher.combine(glucoseDate)
        hasher.combine(sgv)
        hasher.combine(delta)
        hasher.combine(direction)
        hasher.combine(noise)
        hasher.combine(units_hint)
        hasher.combine(iob)
        hasher.combine(tbr)
        hasher.combine(cob)
        hasher.combine(eventualBG)
        hasher.combine(isf)
        hasher.combine(therapyISF)
        hasher.combine(sensRatio)
        hasher.combine(displayPrimaryAttributeChoice)
        hasher.combine(displaySecondaryAttributeChoice)
        hasher.combine(glucoseColorScheme)
        hasher.combine(targetGlucose)
        hasher.combine(boostPhase)
        hasher.combine(boostDose)
        hasher.combine(boostMealState)
        hasher.combine(boostDoseTone)
        hasher.combine(boostDate)
    }

    enum CodingKeys: String, CodingKey {
        case date
        case glucoseDate
        case sgv
        case delta
        case direction
        case noise
        case units_hint
        case iob
        case tbr
        case cob
        case eventualBG
        case isf
        case therapyISF
        case sensRatio
        case displayPrimaryAttributeChoice
        case displaySecondaryAttributeChoice
        case glucoseColorScheme
        case targetGlucose
        case boostPhase
        case boostDose
        case boostMealState
        case boostDoseTone
        case boostDate
    }

    /// Custom encoding that excludes nil values from the JSON output
    /// Double values are rounded to 2 decimal places to prevent floating point artifacts
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(date, forKey: .date)
        try container.encodeIfPresent(glucoseDate, forKey: .glucoseDate)
        try container.encodeIfPresent(sgv, forKey: .sgv)
        try container.encodeIfPresent(delta, forKey: .delta)
        try container.encodeIfPresent(direction, forKey: .direction)
        try container.encodeIfPresent(noise, forKey: .noise)
        try container.encodeIfPresent(units_hint, forKey: .units_hint)
        // Round Double values to 2 decimal places to prevent floating point artifacts like "0.5600000000000001"
        try container.encodeIfPresent(iob?.roundedDouble(toPlaces: 2), forKey: .iob)
        try container.encodeIfPresent(tbr?.roundedDouble(toPlaces: 2), forKey: .tbr)
        try container.encodeIfPresent(cob, forKey: .cob)
        try container.encodeIfPresent(eventualBG, forKey: .eventualBG)
        try container.encodeIfPresent(isf, forKey: .isf)
        try container.encodeIfPresent(therapyISF, forKey: .therapyISF)
        try container.encodeIfPresent(sensRatio?.roundedDouble(toPlaces: 2), forKey: .sensRatio)
        try container.encodeIfPresent(displayPrimaryAttributeChoice, forKey: .displayPrimaryAttributeChoice)
        try container.encodeIfPresent(displaySecondaryAttributeChoice, forKey: .displaySecondaryAttributeChoice)
        try container.encodeIfPresent(glucoseColorScheme, forKey: .glucoseColorScheme)
        try container.encodeIfPresent(targetGlucose, forKey: .targetGlucose)
        try container.encodeIfPresent(boostPhase, forKey: .boostPhase)
        try container.encodeIfPresent(boostDose, forKey: .boostDose)
        try container.encodeIfPresent(boostMealState, forKey: .boostMealState)
        try container.encodeIfPresent(boostDoseTone, forKey: .boostDoseTone)
        try container.encodeIfPresent(boostDate, forKey: .boostDate)
    }
}
