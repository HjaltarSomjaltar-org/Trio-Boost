import Foundation
import Testing
@testable import Trio

struct BGTPActivityStatisticsTests {
    @Test func missingStepsAreNotZero() {
        let start = Date(timeIntervalSince1970: 0)
        let days = [
            BGTPActivityStatistics.Day(date: start, steps: 1200),
            BGTPActivityStatistics.Day(date: start.addingTimeInterval(86400)),
            BGTPActivityStatistics.Day(date: start.addingTimeInterval(172800), steps: 0)
        ]
        let report = BGTPActivityStatistics(days: days, cycles: [], start: start, end: start.addingTimeInterval(259200))
        #expect(report.stepDays == 2)
        #expect(report.totalSteps == 1200)
        #expect(report.meanSteps == 600)
    }

    @Test func measuredModifiersSeparateFromMissingSnapshots() {
        let date = Date()
        let cycles = [75.0, 100, 120, 100].enumerated().map { index, value in
            BGTPActivityStatisticsArchive.Cycle(date: date.addingTimeInterval(Double(index)), percent: value,
                                                glucose: nil, iob: nil, steps60: nil, hasActivitySnapshot: index != 3)
        }
        let report = BGTPActivityStatistics(days: [], cycles: cycles, start: date, end: date.addingTimeInterval(5))
        #expect(report.measuredCycles.count == 3)
        #expect(report.reduced == 1)
        #expect(report.unchanged == 1)
        #expect(report.raised == 1)
    }
}
