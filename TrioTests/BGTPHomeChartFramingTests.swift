import CoreGraphics
import Foundation
import Testing
@testable import Trio

@MainActor struct BGTPHomeChartFramingTests {
    @Test func nowMatchesBolusRailAtDefaultZoom() {
        for width in [CGFloat(280), 350, 390, 600] {
            let axis: CGFloat = 33
            let visibleSeconds = 6.0 * 3600
            let future = HomeLayout.followForecastSeconds(visibleSeconds: visibleSeconds, fullWidth: width, axisGutter: axis)
            let x = width - (width - axis) * CGFloat(future / visibleSeconds)
            let rail = width - HomeLayout.bolusRailWidth(for: width) - HomeLayout.bolusRailGap - 1
            #expect(abs(x - rail) < 0.001)
        }
    }

    @Test func historicStepsSurviveEmptyRefreshAndOverlapsAreNotAdded() {
        let now = Date(timeIntervalSince1970: 100_000)
        let since = now.addingTimeInterval(-72 * 3600)
        let older = PrecisionActivityHistory.Reading(start: now.addingTimeInterval(-1200), end: now.addingTimeInterval(-900), value: 12)
        let overlapping = PrecisionActivityHistory.Reading(start: now.addingTimeInterval(-1300), end: now.addingTimeInterval(-1000), value: 14)
        let new = PrecisionActivityHistory.Reading(start: now.addingTimeInterval(-600), end: now.addingTimeInterval(-300), value: 20)
        #expect(PrecisionActivityHistory.mergeSteps([older], preferred: [], since: since, now: now) == [older])
        #expect(PrecisionActivityHistory.mergeSteps([older], preferred: [overlapping, new], since: since, now: now) == [overlapping, new])
    }
    @Test func heartRateHeaderUsesNewestMeasuredSampleAndShowsAge() {
        let now = Date(timeIntervalSince1970: 100_000)
        func reading(_ secondsAgo: Double, _ value: Double) -> PrecisionActivityHistory.Reading {
            let time = now.addingTimeInterval(-secondsAgo)
            return .init(start: time, end: time, value: value)
        }
        var history = PrecisionActivityHistory()
        #expect(history.headerHeartRate(at: now) == "—")
        history.heartRate = [reading(1200, 80), reading(180, 92), reading(-60, 110), reading(1, 0)]
        #expect(history.headerHeartRate(at: now) == "92 · 3m")
        history.heartRate = [reading(900, 80)]
        #expect(history.headerHeartRate(at: now) == "Last 80 · 15m")
        history.heartRate = [reading(3900, 92)]
        #expect(history.headerHeartRate(at: now) == "Last 92 · 1h 5m")
    }
}
