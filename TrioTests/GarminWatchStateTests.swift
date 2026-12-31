import Foundation
import Testing
@testable import Trio

@Suite("GarminWatchStateTests")
struct GarminWatchStateTests {
    @Test("Boost fields are included in Garmin JSON")
    func boostPayload() throws {
        var state = GarminWatchState()
        state.sgv = 115
        state.iob = 1.2
        state.boostPhase = "Meal under way"
        state.boostDose = "Gave 0.95 U · Meal limit"
        state.boostMealState = "COMMITTED"
        state.boostDoseTone = "limited"
        state.boostDate = 1_800_000_000_000

        let data = try JSONEncoder().encode(state)
        let json = try #require(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        #expect(json["boostPhase"] as? String == state.boostPhase)
        #expect(json["boostDose"] as? String == state.boostDose)
        #expect(json["boostMealState"] as? String == state.boostMealState)
        #expect(json["boostDoseTone"] as? String == state.boostDoseTone)
        #expect((json["boostDate"] as? NSNumber)?.uint64Value == state.boostDate)
        #expect(json["sgv"] as? Int == 115)
        #expect(json["iob"] as? Double == 1.2)
    }

    @Test("Unavailable Boost fields are omitted from Garmin JSON")
    func missingBoostPayload() throws {
        var state = GarminWatchState()
        state.sgv = 115
        state.iob = 1.2
        state.tbr = 0.65
        state.isf = 90
        state.delta = 2
        state.direction = "Flat"

        let data = try JSONEncoder().encode(state)
        let json = try #require(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        for key in ["boostPhase", "boostDose", "boostMealState",
                    "boostDoseTone", "boostDate"] {
            #expect(json[key] == nil)
        }

        #expect(json["sgv"] as? Int == 115)
        #expect(json["iob"] as? Double == 1.2)
        #expect(json["tbr"] as? Double == 0.65)
        #expect(json["isf"] as? Int == 90)
        #expect(json["delta"] as? Int == 2)
        #expect(json["direction"] as? String == "Flat")
    }

    @Test("Every Boost field participates in state equality")
    func boostStateChanges() {
        var original = GarminWatchState()
        original.sgv = 115
        original.iob = 1.2

        var phase = original
        phase.boostPhase = "Watching a rise"

        var dose = original
        dose.boostDose = "No extra bolus"

        var meal = original
        meal.boostMealState = "OBSERVING"

        var tone = original
        tone.boostDoseTone = "limited"

        var date = original
        date.boostDate = 1_800_000_000_000

        for changed in [phase, dose, meal, tone, date] {
            #expect(changed != original)
            #expect(Set([original, changed]).count == 2)
        }

        let copy = original
        #expect(copy == original)
        #expect(copy.hashValue == original.hashValue)
        #expect(Set([original, copy]).count == 1)
    }

    @Test("BGTP scheduled Therapy reference is optional and independent of computed ISF")
    func therapyISFPayload() throws {
        var original = GarminWatchState()
        original.isf = 85
        var state = original
        state.therapyISF = 120.5
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        #expect(json["isf"] as? Int == 85)
        #expect(json["therapyISF"] as? Double == 120.5)
        #expect(state != original)
        #expect(Set([state, original]).count == 2)
        let missing = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        #expect(missing["therapyISF"] == nil)
    }

    @Test("Garmin history retains its original payload format")
    func historicalPayload() throws {
        var current = GarminWatchState()
        current.sgv = 115
        current.iob = 1.2
        current.boostPhase = "Watching a rise"
        current.boostDose = "No extra bolus"
        current.boostMealState = "OBSERVING"
        current.boostDoseTone = "plain"
        current.boostDate = 1_800_000_000_000

        var historical = GarminWatchState()
        historical.sgv = 113
        historical.date = 1_799_999_700_000

        let data = try JSONEncoder().encode([current, historical])
        let json = try #require(
            JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        )

        #expect(json.count == 2)

        let first = try #require(json.first)
        let last = try #require(json.last)

        #expect(first["sgv"] as? Int == 115)
        #expect(first["boostPhase"] as? String == "Watching a rise")
        #expect(last["sgv"] as? Int == 113)
        #expect((last["date"] as? NSNumber)?.uint64Value == historical.date)

        #expect(Set(last.keys) == Set(["sgv", "date"]))
    }

    @Test("BoostGarmin retains its original Connect IQ UUID")
    func boostWatchfaceIdentity() throws {
        let expected = try #require(
            UUID(uuidString: "c87388c1-f2c7-4b3b-aec0-ed1d11af74de")
        )

        #expect(GarminWatchface.boost.watchfaceUUID == expected)
        #expect(GarminWatchface.boost.rawValue == "boost")
        #expect(GarminWatchface.trio.watchfaceUUID != expected)
        #expect(GarminWatchface.swissalpine.watchfaceUUID != expected)
        #expect(GarminWatchface.complication.watchfaceUUID != expected)
        #expect(GarminWatchface.bgtpGarmin.watchfaceUUID != expected)
    }

    @Test("BGTP private beta has its own identity and accepts the original Boost activity payload")
    func bgtpGarminWatchfaceIdentity() throws {
        let beta = try #require(UUID(uuidString: "1345ae6f-5483-4607-a16e-a6176f40a0a9"))
        let original = try #require(GarminWatchface.boost.watchfaceUUID)
        #expect(GarminWatchface.bgtpGarmin.watchfaceUUID == beta)
        #expect(GarminWatchface.bgtpGarmin.rawValue == "bgtpGarmin")
        #expect(Set(GarminWatchface.allCases.compactMap(\.watchfaceUUID)).count == GarminWatchface.allCases.count)
        #expect(GarminWatchface.acceptsBoostActivity(from: beta))
        #expect(GarminWatchface.acceptsBoostActivity(from: original))
        let other = try #require(GarminWatchface.trio.watchfaceUUID)
        #expect(!GarminWatchface.acceptsBoostActivity(from: other))
    }
}
