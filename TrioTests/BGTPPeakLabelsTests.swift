import Foundation
import Testing
@testable import Trio

struct BGTPPeakLabelsTests {
    private func points(_ values: [Int]) -> [BGTPGlucosePoint] {
        values.enumerated().map { index, value in
            BGTPGlucosePoint(date: Date(timeIntervalSince1970: Double(index * 300)), glucose: value)
        }
    }

    @Test func findsConfirmedHighAndLow() {
        let peaks = BGTPPeakPicker.pick(data: points([120, 160, 230, 160, 100, 130, 170]), windowHours: 0.25)
        #expect(peaks.contains { $0.point.glucose == 230 && $0.type == .max })
        #expect(peaks.contains { $0.point.glucose == 100 && $0.type == .min })
    }

    @Test func flatAndIncompleteSeriesDoNotProduceLabels() {
        #expect(BGTPPeakPicker.pick(data: points([100, 100, 100, 100]), windowHours: 1).isEmpty)
        #expect(BGTPPeakPicker.pick(data: points([100, 200]), windowHours: 1).isEmpty)
        #expect(BGTPPeakPicker.pick(data: points([100, 110, 120]), windowHours: 1).isEmpty)
    }

    @Test func placementAvoidsObstacleAndBoundary() {
        let bounds = CGRect(x: 0, y: 0, width: 140, height: 100)
        let obstacle = CGRect(x: 50, y: 5, width: 40, height: 33)
        let label = BGTPPeakLabelPlacement.place(point: CGPoint(x: 70, y: 43),
            size: CGSize(width: 30, height: 18), preferredSide: -1, bounds: bounds, obstacles: [obstacle])
        #expect(label != nil)
        if let label {
            #expect(bounds.contains(label))
            #expect(!obstacle.intersects(label))
        }
        #expect(BGTPPeakLabelPlacement.place(point: CGPoint(x: 70, y: 43),
            size: CGSize(width: 30, height: 18), preferredSide: -1, bounds: bounds, obstacles: [bounds]) == nil)
    }
}
