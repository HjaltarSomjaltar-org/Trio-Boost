import Charts
import SwiftDate
import SwiftUI
import Swinject

extension Stat {
    struct RootView: BaseView {
        enum Constants {
            static let spacing: CGFloat = 16
            static let cornerRadius: CGFloat = 10
            static let backgroundOpacity = 0.1
        }

        let resolver: Resolver
        @Environment(\.colorScheme) var colorScheme
        @Environment(AppState.self) var appState

        @State var state = StateModel()
        @State private var selectedView: StateModel.StatisticViewType = .glucose
        @State private var isGlucoseDaySelected: Bool = false
        @State private var showExportMenu = false

        private var intervalOptions: [Stat.StateModel.StatsTimeIntervalWithToday] {
            state.selectedGlucoseChartType == .percentileByDay || state.selectedGlucoseChartType == .distributionByDay
                ? [.week, .twoWeeks, .month, .total] : Stat.StateModel.StatsTimeIntervalWithToday.allCases
        }

        var body: some View {
            VStack {
                PrecisionStatsSegments("View", selection: $selectedView,
                                       options: StateModel.StatisticViewType.allCases, title: { $0.displayName })
                .padding(.horizontal)

                ScrollView {
                    VStack(spacing: Constants.spacing) {
                        switch selectedView {
                        case .glucose:
                            glucoseView
                        case .insulin:
                            insulinView
                        case .looping:
                            loopingView
                        case .meals:
                            mealsView
                        case .activity:
                            BGTPActivityStatisticsView()
                        }
                    }
                    .padding()
                }
            }
            .background {
                if colorScheme == .dark {
                    PrecisionSettingsBackdrop()
                } else {
                    appState.trioBackgroundColor(for: colorScheme)
                }
            }
            // Dense charts and stat grids shatter at accessibility sizes; cap tighter than the global bound.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .onAppear(perform: configureView)
            .navigationBarTitleDisplayMode(.inline)
            .navigationTitle("Statistics")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: state.hideModal) {
                        Text("Close")
                            .fontWeight(.semibold)
                            .foregroundStyle(BlackGoldChrome.text)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { showExportMenu = true }) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(BlackGoldChrome.metal(in: colorScheme))
                    }
                }
            }
            .sheet(isPresented: $showExportMenu) {
                StatExportMenuView(state: state)
            }
        }

        // MARK: - Stats View

        @ViewBuilder var glucoseView: some View {
            HStack {
                Text("Chart Type")
                    .font(.headline)
                    .foregroundStyle(BlackGoldChrome.text)

                Spacer()

                Picker("Glucose Chart Type", selection: $state.selectedGlucoseChartType) {
                    ForEach(StateModel.GlucoseChartType.allCases, id: \.self) { type in
                        Text(type.displayName)
                    }
                }
                .pickerStyle(.menu)
                .tint(Color.tabBar)
                .onChange(of: state.selectedGlucoseChartType) { _, newValue in
                    // If switching to daily chart and day/today is selected, switch to week
                    if newValue == .percentileByDay || newValue == .distributionByDay,
                       state.selectedIntervalForGlucoseStats == .day || state.selectedIntervalForGlucoseStats == .today
                    {
                        state.selectedIntervalForGlucoseStats = .week
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassPanel(strokeOpacity: 0.70)

            PrecisionStatsSegments("Duration", selection: $state.selectedIntervalForGlucoseStats,
                                   options: intervalOptions, title: { $0.displayName })

            if state.glucoseFromPersistence.isEmpty {
                ContentUnavailableView(
                    String(localized: "No Glucose Data"),
                    systemImage: "chart.bar.fill",
                    description: Text("Glucose statistics will appear here once data is available.")
                )
            } else {
                timeInRangeCard

                if state.selectedGlucoseChartType == .glycemiaRiskIndex {
                    StatCard {
                        GRIExplanationView(result: GRICalculator.calculate(
                            glucoseValues: state.glucoseFromPersistence.map { Int($0.glucose) }
                        ), units: state.units)
                    }
                } else {
                    if !isGlucoseDaySelected && state.selectedGlucoseChartType != .percentileByDay && state
                        .selectedGlucoseChartType != .distributionByDay
                    {
                        glucoseStatsCard
                    }

                    var hintText: String? {
                        switch state.selectedGlucoseChartType {
                        case .glycemiaRiskIndex:
                            nil
                        case .percentileByTime:
                            String(localized: "Tap and hold the AGP graph or Time-in-Range ring to reveal more details.")
                        case .distributionByTime:
                            String(localized: "Tap and hold the Time-in-Range ring to reveal more details.")
                        case .percentileByDay:
                            String(
                                localized: "Tap a percentile or tap and hold a bar to reveal more details. Swipe to scroll through time."
                            )
                        case .distributionByDay:
                            String(
                                localized: "Tap and hold a bar in the chart to reveal more details. Swipe to scroll through time."
                            )
                        }
                    }
                    if let hintText {
                        HStack {
                            Image(systemName: "hand.draw.fill")
                                .foregroundStyle(Color.primary)
                                .padding(.leading)
                            Text(hintText)
                                .foregroundStyle(Color.secondary)
                                .padding(.trailing)
                        }.font(.footnote)
                    }
                }
            }
        }

        private var timeInRangeCard: some View {
            StatCard {
                VStack(spacing: Constants.spacing) {
                    switch state.selectedGlucoseChartType {
                    case .distributionByDay,
                         .percentileByDay:
                        let interval: Stat.StateModel.StatsTimeInterval = {
                            switch state.selectedIntervalForGlucoseStats {
                            case .month,
                                 .total,
                                 .twoWeeks:
                                return Stat.StateModel.StatsTimeInterval(
                                    rawValue: state.selectedIntervalForGlucoseStats.rawValue
                                )!
                            default:
                                return .week
                            }
                        }()

                        if state.selectedGlucoseChartType == .percentileByDay {
                            GlucoseDailyPercentileChart(
                                glucose: state.glucoseFromPersistence,
                                highLimit: state.highLimit,
                                units: state.units,
                                timeInRangeType: state.timeInRangeType,
                                selectedInterval: interval,
                                isDaySelected: $isGlucoseDaySelected,
                                state: state
                            )
                        } else { // if state.selectedGlucoseChartType == .distributionByDay
                            GlucoseDailyDistributionChart(
                                glucose: state.glucoseReadings,
                                highLimit: state.highLimit,
                                units: state.units,
                                timeInRangeType: state.timeInRangeType,
                                selectedInterval: interval,
                                eA1cDisplayUnit: state.eA1cDisplayUnit,
                                isDaySelected: $isGlucoseDaySelected,
                                state: state
                            )
                        }

                    case .glycemiaRiskIndex:
                        GRIChartView(result: GRICalculator.calculate(
                            glucoseValues: state.glucoseFromPersistence.map { Int($0.glucose) }
                        ), units: state.units)

                    case .percentileByTime:
                        GlucosePercentileChart(
                            glucose: state.glucoseFromPersistence,
                            highLimit: state.highLimit,
                            timeInRangeType: state.timeInRangeType,
                            units: state.units,
                            hourlyStats: state.hourlyStats,
                            isToday: state.selectedIntervalForGlucoseStats == .today
                        )

                    case .distributionByTime:
                        GlucoseDistributionChart(
                            glucose: state.glucoseReadings,
                            highLimit: state.highLimit,
                            lowLimit: state.lowLimit,
                            units: state.units,
                            glucoseRangeStats: state.glucoseRangeStats,
                            timeInRangeType: state.timeInRangeType
                        )
                    }
                }
            }
        }

        private var glucoseStatsCard: some View {
            StatCard {
                VStack(spacing: Constants.spacing) {
                    GlucoseSectorChart(
                        highLimit: state.highLimit,
                        units: state.units,
                        glucose: state.glucoseFromPersistence,
                        timeInRangeType: state.timeInRangeType,
                        showChart: true
                    )

                    Divider()

                    GlucoseMetricsView(
                        units: state.units,
                        eA1cDisplayUnit: state.eA1cDisplayUnit,
                        glucose: state.glucoseFromPersistence
                    )
                }
            }
        }

        @ViewBuilder var insulinView: some View {
            HStack {
                Text("Chart Type")
                    .font(.headline)
                    .foregroundStyle(BlackGoldChrome.text)

                Spacer()

                Picker("Insulin Chart Type", selection: $state.selectedInsulinChartType) {
                    ForEach(StateModel.InsulinChartType.allCases, id: \.self) { type in
                        Text(type.displayName)
                    }
                }.pickerStyle(.menu)
                .tint(Color.tabBar)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassPanel(strokeOpacity: 0.70)

            PrecisionStatsSegments("Duration", selection: $state.selectedIntervalForInsulinStats,
                                   options: StateModel.StatsTimeInterval.allCases, title: { $0.displayName })

            StatCard {
                switch state.selectedInsulinChartType {
                case .totalDailyDose:
                    if state.dailyTDDStats.isEmpty {
                        ContentUnavailableView(
                            String(localized: "No TDD Data"),
                            systemImage: "chart.bar.xaxis",
                            description: Text("Total Daily Doses will appear here once data is available.")
                        )
                    } else {
                        TotalDailyDoseChart(
                            selectedInterval: $state.selectedIntervalForInsulinStats,
                            tddStats: state.selectedIntervalForInsulinStats == .day ?
                                state.hourlyTDDStats : state.dailyTDDStats,
                            state: state
                        )
                    }

                case .bolusDistribution:
                    var hasBolusData: Bool {
                        state.dailyBolusStats.contains { $0.manualBolus > 0 || $0.smb > 0 || $0.external > 0 }
                    }

                    if state.dailyBolusStats.isEmpty || !hasBolusData {
                        ContentUnavailableView(
                            String(localized: "No Bolus Data"),
                            systemImage: "cross.vial",
                            description: Text("Bolus statistics will appear here once data is available.")
                        )
                    } else {
                        BolusStatsView(
                            selectedInterval: $state.selectedIntervalForInsulinStats,
                            bolusStats: state.selectedIntervalForInsulinStats == .day ?
                                state.hourlyBolusStats : state.dailyBolusStats,
                            state: state
                        )
                    }
                }
            }

            HStack {
                Image(systemName: "hand.draw.fill").foregroundStyle(Color.primary)
                VStack(alignment: .leading) {
                    Text("Swipe the chart to scroll through time.")
                    Text("Tap and hold a bar to reveal more details.")
                }.foregroundStyle(Color.secondary)
            }.font(.footnote)
        }

        @ViewBuilder var loopingView: some View {
            HStack {
                Text("Chart Type")
                    .font(.headline)
                    .foregroundStyle(BlackGoldChrome.text)

                Spacer()

                Picker("Looping Chart Type", selection: $state.selectedLoopingChartType) {
                    ForEach(StateModel.LoopingChartType.allCases, id: \.self) { type in
                        Text(type.displayName)
                    }
                }.pickerStyle(.menu)
                .tint(Color.tabBar)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassPanel(strokeOpacity: 0.70)

            PrecisionStatsSegments("Duration", selection: $state.selectedIntervalForLoopStats,
                                   options: StateModel.StatsTimeIntervalWithToday.allCases, title: { $0.displayName })

            StatCard {
                switch state.selectedLoopingChartType {
                case .loopingPerformance:
                    if state.loopStatRecords.isEmpty {
                        ContentUnavailableView(
                            String(localized: "No Loop Data"),
                            systemImage: "clock.arrow.2.circlepath",
                            description: Text("Loop statistics will appear here once data is available.")
                        )
                    } else {
                        loopingChartView
                        loopStats
                    }
                case .cgmConnectionTrace,
                     .trioUpTime:
                    // TODO: Trio Up-Time Chart & CGM Connection Trace Chart
                    ContentUnavailableView(
                        String(localized: "Coming soon."),
                        systemImage: "hourglass",
                        description: Text(state.selectedLoopingChartType.displayName)
                    )
                }
            }
        }

        private var loopingChartView: some View {
            VStack(spacing: Constants.spacing) {
                LoopBarChartView(
                    loopStatRecords: state.loopStatRecords,
                    selectedInterval: state.selectedIntervalForLoopStats,
                    statsData: state.loopStats
                )
            }
        }

        private var loopStats: some View {
            VStack(spacing: Constants.spacing) {
                LoopStatsView(
                    statsData: state.loopStats
                )
            }
        }

        @ViewBuilder var mealsView: some View {
            HStack {
                Text("Chart Type")
                    .font(.headline)
                    .foregroundStyle(BlackGoldChrome.text)

                Spacer()

                Picker("Meal Chart Type", selection: $state.selectedMealChartType) {
                    ForEach(StateModel.MealChartType.allCases, id: \.self) { type in
                        Text(type.displayName)
                    }
                }.pickerStyle(.menu)
                .tint(Color.tabBar)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassPanel(strokeOpacity: 0.70)

            PrecisionStatsSegments("Duration", selection: $state.selectedIntervalForMealStats,
                                   options: StateModel.StatsTimeInterval.allCases, title: { $0.displayName })

            StatCard {
                switch state.selectedMealChartType {
                case .totalMeals:
                    var hasMealData: Bool {
                        state.dailyMealStats.contains { $0.carbs > 0 || $0.fat > 0 || $0.protein > 0 }
                    }

                    if state.dailyMealStats.isEmpty || !hasMealData {
                        ContentUnavailableView(
                            String(localized: "No Meal Data"),
                            systemImage: "fork.knife",
                            description: Text("Meal statistics will appear here once data is available.")
                        )
                    } else {
                        MealStatsView(
                            selectedInterval: $state.selectedIntervalForMealStats,
                            mealStats: state.selectedIntervalForMealStats == .day ?
                                state.hourlyMealStats : state.dailyMealStats,
                            state: state
                        )
                    }
                case .mealToHypoHyperDistribution:
                    // TODO: Meal to Hypoglycemia/Hyperglycemia Distribution
                    ContentUnavailableView(
                        String(localized: "Coming soon."),
                        systemImage: "hourglass",
                        description: Text(state.selectedMealChartType.displayName)
                    )
                }
            }

            HStack {
                Image(systemName: "hand.draw.fill").foregroundStyle(Color.primary)
                VStack(alignment: .leading) {
                    Text("Swipe the chart to scroll through time.")
                    Text("Tap and hold a bar to reveal more details.")
                }.foregroundStyle(Color.secondary)
            }.font(.footnote)
        }
    }
}

// MARK: - Supporting Views

struct StatCard<Content: View>: View {
    let content: Content
    @Environment(\.colorScheme) private var colorScheme

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        if colorScheme == .dark {
            content
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassPanel(strokeOpacity: 0.70, strokeWidth: 1)
        } else {
            content
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: Stat.RootView.Constants.cornerRadius)
                        .fill(Color.secondary.opacity(Stat.RootView.Constants.backgroundOpacity))
                )
        }
    }
}


/// BGTP segmented selector. Keep native Picker behavior for light mode and
/// accessibility contrast/transparency preferences.
struct PrecisionStatsSegments<Selection: Hashable>: View {
    let label: LocalizedStringKey
    @Binding var selection: Selection
    let options: [Selection]
    let title: (Selection) -> String

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(_ label: LocalizedStringKey, selection: Binding<Selection>, options: [Selection],
         title: @escaping (Selection) -> String) {
        self.label = label
        _selection = selection
        self.options = options
        self.title = title
    }

    var body: some View {
        if colorScheme == .dark && contrast != .increased && !reduceTransparency {
            HStack(spacing: 3) {
                PrecisionSelectorFastener()
                ForEach(options, id: \.self) { option in
                    let selected = selection == option
                    Button {
                        selection = option
                    } label: {
                        Text(title(option))
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .foregroundStyle(selected ? Color.black : BlackGoldChrome.text)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background {
                                PrecisionSelectorFace(selected: selected)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .overlay(alignment: .trailing) {
                        if let last = options.last, option != last {
                            Rectangle()
                                .fill(BlackGoldChrome.champagne.opacity(0.42))
                                .frame(width: 0.5, height: 23)
                                .offset(x: 1.5)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                }
                PrecisionSelectorFastener()
            }
            .padding(4)
            .background { PrecisionSelectorRail() }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(label))
        } else {
            Picker(label, selection: $selection) {
                ForEach(options, id: \.self) { option in
                    Text(title(option)).tag(option)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}

/// Decorative chrome specific to segmented selectors; other BGTP plates are unchanged.
private struct PrecisionSelectorRail: View {
    var body: some View {
        let shape = PrecisionBezel(cut: 10)
        ZStack {
            shape.fill(Color(white: 0.025))
            shape.fill(LinearGradient(
                colors: [Color(white: 0.10), Color(white: 0.035), Color(white: 0.075)],
                startPoint: .top, endPoint: .bottom
            ))
            PrecisionBrushedMetal()
                .clipShape(shape)
            BlackGoldRim(shape: shape, bandWidth: 2.4)
            shape.inset(by: 3)
                .strokeBorder(BlackGoldChrome.champagne.opacity(0.42), lineWidth: 0.55)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct PrecisionSelectorFace: View {
    let selected: Bool

    var body: some View {
        let shape = PrecisionBezel(cut: 6)
        ZStack {
            if selected {
                shape.fill(LinearGradient(
                    stops: [
                        .init(color: BlackGoldChrome.highlight, location: 0),
                        .init(color: Color(red: 0.88, green: 0.73, blue: 0.42), location: 0.22),
                        .init(color: Color(red: 0.95, green: 0.82, blue: 0.53), location: 0.52),
                        .init(color: Color(red: 0.76, green: 0.57, blue: 0.28), location: 1)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
                PrecisionBrushedMetal(gold: true)
                    .opacity(0.90)
                    .clipShape(shape)
                shape.strokeBorder(
                    LinearGradient(colors: [BlackGoldChrome.highlight, BlackGoldChrome.bronze],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
                shape.inset(by: 1.8)
                    .strokeBorder(BlackGoldChrome.highlight.opacity(0.58), lineWidth: 0.55)
            } else {
                shape.fill(LinearGradient(
                    colors: [Color(white: 0.105), Color(white: 0.034), Color(white: 0.065)],
                    startPoint: .top, endPoint: .bottom
                ))
                PrecisionBrushedMetal()
                    .clipShape(shape)
                shape.strokeBorder(Color.white.opacity(0.09), lineWidth: 0.55)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct PrecisionSelectorFastener: View {
    var body: some View {
        Circle()
            .fill(BlackGoldChrome.buttonMetal)
            .overlay {
                Circle().strokeBorder(BlackGoldChrome.highlight.opacity(0.78), lineWidth: 0.45)
            }
            .overlay {
                Capsule().fill(BlackGoldChrome.charcoal)
                    .frame(width: 3.8, height: 0.8)
                    .rotationEffect(.degrees(-32))
            }
            .frame(width: 6, height: 6)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Detail popovers retain their semantic series outline but use BGTP's
/// graphite/metal surface rather than the old navy rounded card.
struct PrecisionStatPopoverBackground: View {
    let seriesColor: Color
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            BlackGoldInstrumentPlate(quiet: false, radius: 10)
                .overlay {
                    PrecisionBezel(cut: 8).inset(by: 3)
                        .strokeBorder(seriesColor.opacity(0.85), lineWidth: 1)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white.opacity(0.95))
                .overlay {
                    RoundedRectangle(cornerRadius: 4).stroke(seriesColor, lineWidth: 2)
                }
                .shadow(color: Color.secondary, radius: 2)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
