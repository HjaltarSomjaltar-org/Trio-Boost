import Charts
import HealthKit
import SwiftUI

/// Append-only-for-the-day, bounded display archive. No read path from the algorithm.
/// Day files avoid repeatedly rewriting 90 days of raw sensor readings.
enum BGTPActivityStatisticsArchive {
    struct Cycle: Codable, Sendable {
        let date: Date
        let percent: Double
        let glucose: Double?
        let iob: Double?
        let steps60: Int?
        let hasActivitySnapshot: Bool?
    }

    struct GarminDay: Codable, Sendable {
        var hr: [GarminActivityStore.Sample] = []
        var steps: [GarminActivityStore.Sample] = []
    }

    private static let queue = DispatchQueue(label: "bgtp.activity.statistics.archive", qos: .utility)
    private static func day(_ date: Date) -> Int { Int(floor(date.timeIntervalSince1970 / 86400)) }
    private static func day(_ sample: GarminActivityStore.Sample) -> Int {
        day(Date(timeIntervalSince1970: sample.endMs / 1000))
    }
    private static func read<T: Decodable>(_ type: T.Type, name: String) -> T? {
        BGTPActivityArchive.read(name).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
    private static func write<T: Encodable>(_ value: T, name: String) {
        if let data = try? JSONEncoder().encode(value) {
            BGTPActivityArchive.write(data, name: name)
        }
    }

    static func storeGarmin(hr: [GarminActivityStore.Sample], steps: [GarminActivityStore.Sample], now: Date) {
        queue.async {
            let heart = Dictionary(grouping: hr.filter { $0.endMs.isFinite && $0.value.isFinite && $0.value > 0 }, by: { day($0) })
            let step = Dictionary(grouping: steps.filter { $0.endMs.isFinite && $0.startMs.isFinite && $0.value.isFinite && $0.value >= 0 }, by: { day($0) })
            let cutoff = day(now) - 90
            for key in Set(heart.keys).union(step.keys) where key >= cutoff && key <= day(now) {
                let name = "stat-garmin-\(key).json"
                var stored = read(GarminDay.self, name: name) ?? GarminDay()
                func merged(_ a: [GarminActivityStore.Sample], _ b: [GarminActivityStore.Sample]) -> [GarminActivityStore.Sample] {
                    var rows: [Double: GarminActivityStore.Sample] = [:]
                    for row in a + b { rows[row.endMs] = row }
                    return rows.values.sorted { $0.endMs < $1.endMs }
                }
                stored.hr = merged(stored.hr, heart[key] ?? [])
                stored.steps = merged(stored.steps, step[key] ?? [])
                write(stored, name: name)
            }
            BGTPActivityArchive.prune(prefix: "stat-garmin-", beforeDay: cutoff)
        }
    }

    static func storeCycle(date: Date, percent: Double, glucose: Double?, iob: Double?, steps60: Int?, hasActivitySnapshot: Bool) {
        guard percent.isFinite, percent > 0 else { return }
        queue.async {
            let key = day(date)
            let name = "stat-boost-\(key).json"
            var rows = read([Cycle].self, name: name) ?? []
            rows.removeAll { $0.date == date }
            rows.append(Cycle(date: date, percent: percent, glucose: glucose, iob: iob, steps60: steps60, hasActivitySnapshot: hasActivitySnapshot))
            write(rows, name: name)
            BGTPActivityArchive.prune(prefix: "stat-boost-", beforeDay: day(Date()) - 90)
        }
    }

    static func history(start: Date, end: Date) -> (GarminDay, [Cycle]) {
        queue.sync {
            var garmin = GarminDay()
            var cycles: [Cycle] = []
            let first = max(day(start) - 1, day(end) - 91)
            guard first <= day(end) else { return (garmin, cycles) }
            for key in first ... day(end) {
                if let row = read(GarminDay.self, name: "stat-garmin-\(key).json") {
                    garmin.hr += row.hr
                    garmin.steps += row.steps
                }
                cycles += read([Cycle].self, name: "stat-boost-\(key).json") ?? []
            }
            return (garmin, cycles.filter { $0.date >= start && $0.date <= end })
        }
    }
}

struct BGTPActivityStatistics: Sendable {
    struct Day: Identifiable, Sendable {
        let date: Date
        var hr: Double?
        var maxHR: Double?
        var resting: Double?
        var steps: Double?
        var stepSource: String?
        var id: Date { date }
    }

    let days: [Day]
    let cycles: [BGTPActivityStatisticsArchive.Cycle]
    let start: Date
    let end: Date
    var meanHR: Double? { Self.mean(days.compactMap(\.hr)) }
    var restingHR: Double? { Self.mean(days.compactMap(\.resting)) }
    var maxHR: Double? { days.compactMap(\.maxHR).max() }
    var stepDays: Int { days.compactMap(\.steps).count }
    var hrDays: Int { days.compactMap(\.hr).count }
    var meanSteps: Double? { Self.mean(days.compactMap(\.steps)) }
    var totalSteps: Double? { stepDays > 0 ? days.compactMap(\.steps).reduce(0, +) : nil }
    var measuredCycles: [BGTPActivityStatisticsArchive.Cycle] { cycles.filter { $0.hasActivitySnapshot == true } }
    var reduced: Int { measuredCycles.filter { $0.percent < 99.5 }.count }
    var unchanged: Int { measuredCycles.filter { $0.percent >= 99.5 && $0.percent <= 100.5 }.count }
    var raised: Int { measuredCycles.count - reduced - unchanged }

    private static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private struct HealthDay: Sendable {
        let date: Date
        let value: Double
        let maximum: Double?
    }

    @MainActor private static func healthDays(
        _ identifier: HKQuantityTypeIdentifier, start: Date, end: Date, sum: Bool
    ) async -> [HealthDay] {
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKQuantityType.quantityType(forIdentifier: identifier) else { return [] }
        let store = HKHealthStore()
        let unit = sum ? HKUnit.count() : HKUnit.count().unitDivided(by: .minute())
        let values: [HealthDay]? = await answer(within: 8, else: nil) { finish in
            let query = HKStatisticsCollectionQuery(
                quantityType: type,
                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: end),
                options: sum ? .cumulativeSum : [.discreteAverage, .discreteMax],
                anchorDate: Calendar.current.startOfDay(for: start),
                intervalComponents: DateComponents(day: 1)
            )
            query.initialResultsHandler = { _, collection, error in
                guard error == nil, let collection else { finish(nil); return }
                var rows: [HealthDay] = []
                collection.enumerateStatistics(from: start, to: end) { stats, _ in
                    let quantity = sum ? stats.sumQuantity() : stats.averageQuantity()
                    guard let value = quantity?.doubleValue(for: unit), value.isFinite, value >= 0 else { return }
                    let maximum = sum ? nil : stats.maximumQuantity()?.doubleValue(for: unit)
                    rows.append(HealthDay(date: stats.startDate, value: value, maximum: maximum))
                }
                finish(rows)
            }
            store.execute(query)
        }
        return values ?? []
    }

    @MainActor static func load(start: Date, end: Date) async -> Self {
        async let heart = healthDays(.heartRate, start: start, end: end, sum: false)
        async let resting = healthDays(.restingHeartRate, start: start, end: end, sum: false)
        async let steps = healthDays(.stepCount, start: start, end: end, sum: true)
        let (hkHR, hkRest, hkSteps) = await (heart, resting, steps)
        let archived = BGTPActivityStatisticsArchive.history(start: start, end: end)
        let sinceMs = start.timeIntervalSince1970 * 1000
        let nowMs = end.timeIntervalSince1970 * 1000
        let direct = GarminActivityStore.shared
        let calendar = Calendar.current
        func grouped(_ rows: [GarminActivityStore.Sample]) -> [Date: [GarminActivityStore.Sample]] {
            var unique: [Double: GarminActivityStore.Sample] = [:]
            for row in rows where row.endMs >= sinceMs && row.endMs <= nowMs { unique[row.endMs] = row }
            return Dictionary(grouping: unique.values, by: { calendar.startOfDay(for: Date(timeIntervalSince1970: $0.endMs / 1000)) })
        }
        let directHR = grouped(archived.0.hr + direct.chartHeartRate(sinceMs: sinceMs, nowMs: nowMs))
        let directSteps = grouped(archived.0.steps + direct.chartStepSamples(sinceMs: sinceMs, nowMs: nowMs))
        let hrByDay = Dictionary(hkHR.map { ($0.date, $0) }, uniquingKeysWith: { _, latest in latest })
        let restByDay = Dictionary(hkRest.map { ($0.date, $0) }, uniquingKeysWith: { _, latest in latest })
        let stepsByDay = Dictionary(hkSteps.map { ($0.date, $0) }, uniquingKeysWith: { _, latest in latest })
        var days: [Day] = []
        var date = calendar.startOfDay(for: start)
        while date <= end, days.count <= 92 {
            let hr = directHR[date]?.map(\.value).filter { $0 > 0 && $0.isFinite } ?? []
            // Prefer a single HealthKit daily aggregate. Never add duplicate Garmin counts.
            // If HealthKit has no data, Garmin intervals are observed subtotals, not a full-day estimate.
            let recorded = directSteps[date]?.filter {
                let a = Date(timeIntervalSince1970: $0.startMs / 1000)
                let b = Date(timeIntervalSince1970: $0.endMs / 1000)
                return a >= start && b <= end && a < b && calendar.isDate(a, inSameDayAs: b)
            } ?? []
            days.append(Day(
                date: date, hr: hrByDay[date]?.value ?? mean(hr), maxHR: hrByDay[date]?.maximum ?? hr.max(),
                resting: restByDay[date]?.value,
                steps: stepsByDay[date]?.value ?? (recorded.isEmpty ? nil : recorded.map(\.value).reduce(0, +)),
                stepSource: stepsByDay[date] != nil ? "Apple Health" : (recorded.isEmpty ? nil : "Garmin (observed intervals)")
            ))
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            date = next
        }
        return Self(days: days, cycles: archived.1, start: start, end: end)
    }
}

struct BGTPActivityStatisticsView: View {
    @State private var range: Stat.StateModel.StatsTimeInterval = .month
    @State private var report: BGTPActivityStatistics?

    var body: some View {
        VStack(spacing: 12) {
            PrecisionStatsSegments("Duration", selection: $range,
                                   options: Stat.StateModel.StatsTimeInterval.allCases, title: { $0.displayName })
            if let report {
                BGTPActivityReportContent(report: report, compact: false)
            } else {
                ProgressView().tint(BlackGoldChrome.gold)
            }
        }
        .task(id: range) {
            report = nil
            let result = await BGTPActivityStatistics.load(start: range.periodStart, end: Date())
            if !Task.isCancelled { report = result }
        }
    }
}

struct BGTPActivityReportContent: View {
    let report: BGTPActivityStatistics
    let compact: Bool
    private let hrColor = PrecisionActivityHistory.hrColor
    private let stepColor = PrecisionActivityHistory.stepColor

    private func number(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(0))) } ?? "—"
    }

    // Each observed calendar day has one complete, equally sized plot slot.
    // The rolling report window still controls the actual aggregation, not the axis.
    private var dayDomain: ClosedRange<Double> {
        -0.5 ... (Double(max(report.days.count, 1)) - 0.5)
    }

    private var dayTicks: [Double] {
        let count = report.days.count
        guard count > 0 else { return [] }
        if count <= 4 { return (0..<count).map { Double($0) } }
        let intervals = compact ? 3 : 4
        return (0...intervals).map { index in
            (Double(index) * Double(count - 1) / Double(intervals)).rounded()
        }
    }

    private var restingColor: Color { hrColor.opacity(0.65) }

    private func segments(for value: KeyPath<BGTPActivityStatistics.Day, Double?>) -> [[Int]] {
        report.days.indices.reduce(into: [[Int]]()) { groups, index in
            guard report.days[index][keyPath: value] != nil else { return }
            if groups.last?.last == index - 1 {
                groups[groups.count - 1].append(index)
            } else {
                groups.append([index])
            }
        }
    }

    private var dailyAxis: some AxisContent {
        AxisMarks(values: dayTicks) { value in
            AxisGridLine()
            if let position = value.as(Double.self),
               report.days.indices.contains(Int(position)) {
                let index = Int(position)
                AxisValueLabel(anchor: report.days.count <= 4 ? .top : (index == 0 ? .topLeading : (index == report.days.count - 1 ? .topTrailing : .top))) {
                    Text(report.days[index].date, format: .dateTime.day().month(.abbreviated))
                        .font(.caption2)
                        .lineLimit(1)
                }
            }
        }
    }

    private func heartLegendItem(_ title: LocalizedStringKey, color: Color, dashed: Bool) -> some View {
        HStack(spacing: 5) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 3))
                path.addLine(to: CGPoint(x: 20, y: 3))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, dash: dashed ? [4, 3] : []))
            .frame(width: 20, height: 6)
            Text(title)
                .font(.caption2)
        }
    }

    var body: some View {
        let meanSegments = segments(for: \.hr)
        let restingSegments = segments(for: \.resting)
        VStack(alignment: .leading, spacing: compact ? 9 : 14) {
            HStack(alignment: .top, spacing: 8) {
                metric("Mean daily HR", value: number(report.meanHR) + " bpm", detail: "Resting: " + number(report.restingHR) + " · Max: " + number(report.maxHR), color: hrColor)
                metric("Recorded steps", value: number(report.totalSteps), detail: "Daily mean: " + number(report.meanSteps), color: stepColor)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Heart Rate (bpm)").font(.headline).foregroundStyle(hrColor)
                Chart {
                    ForEach(meanSegments.indices, id: \.self) { segment in
                        ForEach(meanSegments[segment], id: \.self) { index in
                            if let value = report.days[index].hr {
                                LineMark(x: .value("Day", Double(index)), y: .value("Daily mean", value),
                                         series: .value("Series", "mean-\(segment)"))
                                    .foregroundStyle(hrColor)
                            }
                        }
                    }
                    ForEach(restingSegments.indices, id: \.self) { segment in
                        ForEach(restingSegments[segment], id: \.self) { index in
                            if let value = report.days[index].resting {
                                LineMark(x: .value("Day", Double(index)), y: .value("Resting HR", value),
                                         series: .value("Series", "resting-\(segment)"))
                                    .foregroundStyle(restingColor)
                                    .lineStyle(StrokeStyle(lineWidth: 1.8, dash: [4, 3]))
                            }
                        }
                    }
                    ForEach(report.days.indices, id: \.self) { index in
                        let day = report.days[index]
                        if let value = day.hr {
                            PointMark(x: .value("Day", Double(index)), y: .value("Daily mean", value))
                                .foregroundStyle(hrColor).symbolSize(22)
                        }
                        if let value = day.resting {
                            PointMark(x: .value("Day", Double(index)), y: .value("Resting HR", value))
                                .foregroundStyle(restingColor).symbolSize(16)
                        }
                    }
                }
                .chartXScale(domain: dayDomain)
                .chartXAxis { dailyAxis }
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: compact ? 125 : 155)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) {
                        heartLegendItem("Daily mean", color: hrColor, dashed: false)
                        heartLegendItem("Resting HR", color: restingColor, dashed: true)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        heartLegendItem("Daily mean", color: hrColor, dashed: false)
                        heartLegendItem("Resting HR", color: restingColor, dashed: true)
                    }
                }
                Text("\(report.hrDays) / \(report.days.count) days with HR samples").font(.caption2)
            }
            .padding(9).bgtpPDFPanel()
            VStack(alignment: .leading, spacing: 6) {
                Text("Steps per day").font(.headline).foregroundStyle(stepColor)
                Chart {
                    ForEach(report.days.indices, id: \.self) { index in
                        if let steps = report.days[index].steps {
                            // Bound each bar to its day slot, including partial first/last days.
                            RectangleMark(
                                xStart: .value("Day start", Double(index) - 0.34),
                                xEnd: .value("Day end", Double(index) + 0.34),
                                yStart: .value("Steps baseline", 0.0),
                                yEnd: .value("Steps", steps)
                            )
                            .foregroundStyle(LinearGradient(colors: [stepColor, stepColor.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                        }
                    }
                }
                .chartXScale(domain: dayDomain)
                .chartXAxis { dailyAxis }
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: compact ? 125 : 155)
                Text("\(report.stepDays) / \(report.days.count) days with step samples · Apple Health preferred; Garmin fallback is observed intervals only.")
                    .font(.caption2)
            }
            .padding(9).bgtpPDFPanel()
            VStack(alignment: .leading, spacing: 7) {
                Text("Boost Activity Impact").font(.headline)
                if report.measuredCycles.isEmpty {
                    Text("No recorded active Boost decisions with an activity snapshot in this period.").font(.caption)
                } else {
                    impact("Reduced", count: report.reduced, color: .green)
                    impact("Unmodified", count: report.unchanged, color: BlackGoldChrome.text)
                    impact("Raised", count: report.raised, color: .orange)
                    Text("\(report.measuredCycles.count) active Boost cycles with activity snapshots · profile modifier, not administered insulin.")
                        .font(.caption2)
                }
                if report.cycles.count > report.measuredCycles.count {
                    Text("\(report.cycles.count - report.measuredCycles.count) cycles without an activity snapshot excluded from shares.").font(.caption2)
                }
                Text("Unmeasured activity is not counted as zero. Partial days are included as observed.")
                    .font(.caption2)
                    .foregroundStyle(Color.secondary)
            }
            .padding(9).bgtpPDFPanel()
        }
        .foregroundStyle(BlackGoldChrome.text)
    }

    private func metric(_ label: String, value: String, detail: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.bold())
            Text(value).font(compact ? .title3.bold() : .title2.bold()).foregroundStyle(color).monospacedDigit()
            Text(detail).font(.caption2)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bgtpPDFPanel()
    }

    private func impact(_ label: String, count: Int, color: Color) -> some View {
        let share = Double(count) / Double(report.measuredCycles.count)
        return VStack(spacing: 2) {
            HStack {
                Text(label)
                Spacer()
                Text(share, format: .percent.precision(.fractionLength(0))).foregroundStyle(color).monospacedDigit()
            }.font(.caption.bold())
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.gray.opacity(0.25))
                    Capsule().fill(color).frame(width: geo.size.width * CGFloat(share))
                }
            }.frame(height: 5)
        }
    }
}
