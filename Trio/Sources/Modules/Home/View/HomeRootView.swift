import CoreData
import SpriteKit
import SwiftDate
import SwiftUI
import Swinject

extension Home {
    struct RootView: BaseView {
        let resolver: Resolver

        @Environment(\.managedObjectContext) var moc
        @Environment(\.colorScheme) var colorScheme
        @Environment(\.colorSchemeContrast) var colorSchemeContrast
        @Environment(AppState.self) var appState

        @State var state = StateModel()

        @State var settingsPath = NavigationPath()
        @State var settingsSearchHighlight = SettingsSearchHighlight()
        @State var isStatusPopupPresented = false
        @State var showCancelAlert = false
        @State var showCancelConfirmDialog = false
        @State var isConfirmStopOverrideShown = false
        @State var isConfirmStopOverridePresented = false
        @State var isConfirmStopTempTargetShown = false
        @State var isMenuPresented = false
        @State var showTreatments = false
        @State var selectedTab: Int = 0
        @State private var precisionSettingsRootVisible = true
        private static let precisionRailHeight: CGFloat = 65
        static let treatmentTabTag = 4
        // Dedicated brand/message strip, so the Boost text never covers pump,
        // glucose, or loop controls.
        // A little breathing room below the physical status-bar safe area;
        // the rotated upper lobe of the mark extends outside its nominal frame.
        private static let boostHeaderTopPadding: CGFloat = 8
        private static let boostHeaderHeight: CGFloat = 49 + boostHeaderTopPadding
        @State var showQuickPickTreatmentsPicker = false
        @State var showQuickPickTreatmentsNoHistory = false
        @State var showPumpSelection: Bool = false
        @State var showCGMSelection: Bool = false
        @State var pendingPump: PumpCatalogEntry?
        @State var pendingCGM: CGMCatalogEntry?
        @State var showSnoozeSheet: Bool = false
        @State var showManualGlucose: Bool = false
        @State var showReleaseNotes: Bool = false
        @ObservedObject var releaseNotesService = ReleaseNotesService.shared
        // Pull-down-to-force-loop (see HomeRootView+Refresh.swift)
        @State var pullOffset: CGFloat = 0
        @State var isRefreshArmed = false
        @State var isForcingLoop = false
        @State var notificationsDisabled = false
        /// Date under the finger while the chart is scrubbed, else nil. Owned here because the
        /// readout lives in the meal slot, outside the chart.
        @State var chartSelection: Date? = nil
        /// Last scrub position that resolved to a reading / a determination. The readout renders
        /// from these, so holes decay instead of flickering the slot (see `updateChartReadout`).
        /// They outlive the readout itself — it needs values to fade out with.
        @State var chartReadoutDate: Date? = nil
        @State var chartReadoutDeterminationDate: Date? = nil
        /// Whether the readout owns the meal slot. The one thing the fade is keyed on.
        @State var isChartReadoutVisible = false

        @FetchRequest(fetchRequest: OverrideStored.fetch(
            NSPredicate.lastActiveOverride,
            ascending: false,
            fetchLimit: 1
        )) var latestOverride: FetchedResults<OverrideStored>

        @FetchRequest(fetchRequest: TempTargetStored.fetch(
            NSPredicate.lastActiveTempTarget,
            ascending: false,
            fetchLimit: 1
        )) var latestTempTarget: FetchedResults<TempTargetStored>

        var historySFSymbol: String {
            if #available(iOS 17.0, *) {
                return "book.pages"
            } else {
                return "book"
            }
        }

        @Environment(\.dynamicTypeSize) private var bolusRailDynamicType

        /// Fall back to the existing full-width control on small screens and
        /// accessibility text sizes. Keep the chart and cancel control independently tappable.
        private func precisionUsesBolusRail(_ geo: GeometryProxy) -> Bool {
            guard state.bolusProgress != nil, state.lastPumpBolus?.bolus?.amount != nil,
                  state.bolusStatus == .inProgress || state.bolusStatus == .initiating,
                  !bolusRailDynamicType.isAccessibilitySize, geo.size.width >= 350 else { return false }
            let conservativeBottom = HomeLayout.bottomZoneHeight
                + (precisionHasExtraStatsRow ? HomeLayout.statsBannerHeight + HomeLayout.bottomZonePadding : 0)
            return geo.size.height - Self.boostHeaderHeight - HomeLayout.headerHeight
                - HomeLayout.therapyRowsHeight - conservativeBottom >= 245
        }

        @ViewBuilder func mainChart(geo: GeometryProxy) -> some View {
            let usesBolusRail = precisionUsesBolusRail(geo)
            // Fixed dashboard budget includes the single instrument row. Only an active
            // profile needs a dedicated rail above the plotting area.
            let chartHeight = max(
                geo.size.height - Self.boostHeaderHeight - HomeLayout.headerHeight - HomeLayout.therapyRowsHeight - precisionBottomZoneHeight(usesBolusRail: usesBolusRail),
                HomeLayout.chartMinHeight
            )
            let panelWidth = max(geo.size.width - 16, 1)
            let plotWidth = max(panelWidth - 12, 1)
            let bolusRailWidth: CGFloat = usesBolusRail ? 92 : 0
            let hasProfile = state.activeTherapyProfileName != nil
            let railHeight: CGFloat = hasProfile ? 30 : 0
            let plotHeight = max(chartHeight - railHeight - 7 - (hasProfile ? 1 : 0), 1)

            if chartHeight < 195 {
                // Compact devices retain the original graph allocation.
                ZStack {
                    MainChartView(
                        geo: geo,
                        chartHeight: chartHeight,
                        units: state.units,
                        highGlucose: state.highGlucose,
                        lowGlucose: state.lowGlucose,
                        currentGlucoseTarget: state.currentGlucoseTarget,
                        glucoseColorScheme: .dynamicColor,
                        displayXgridLines: state.displayXgridLines,
                        displayYgridLines: state.displayYgridLines,
                        thresholdLines: state.thresholdLines,
                        state: state,
                        selection: $chartSelection
                    )
                }
                // enforce the zone budget; panes flex within it
                .frame(height: chartHeight)
                .overlay(alignment: .topLeading) {
                    if let profileName = state.activeTherapyProfileName {
                        HStack(spacing: 3) {
                            Image(systemName: "person.crop.circle")
                                .font(.system(size: 11, weight: .semibold))
                            Text(profileName)
                                .font(.system(size: 13, weight: .semibold))
                                .fontDesign(.rounded)
                                .lineLimit(1)
                        }
                        .foregroundStyle(BlackGoldChrome.mutedText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .glassMaterialFill(Capsule())
                        .frame(height: chartHeight * 0.10)
                        .padding(.leading, 16)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("Active profile \(profileName)"))
                    }
                }

            } else {
                VStack(spacing: 1) {
                    if let profileName = state.activeTherapyProfileName {
                        HStack(spacing: 6) {
                            HStack(spacing: 3) {
                                Image(systemName: "person.crop.circle")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(profileName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(BlackGoldChrome.mutedText)
                            .padding(.horizontal, 4)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text("Active profile \(profileName)"))
                            Spacer(minLength: 0)
                        }
                        .frame(height: railHeight)
                    }
                    // Keep the entire chart viewport, scale and pan state unchanged.
                    // Temporarily mask the far-right prediction area under the bolus rail.
                    MainChartView(
                        geo: geo,
                        chartHeight: plotHeight,
                        availableWidth: plotWidth,
                        units: state.units,
                        highGlucose: state.highGlucose,
                        lowGlucose: state.lowGlucose,
                        currentGlucoseTarget: state.currentGlucoseTarget,
                        glucoseColorScheme: .dynamicColor,
                        displayXgridLines: state.displayXgridLines,
                        displayYgridLines: state.displayYgridLines,
                        thresholdLines: state.thresholdLines,
                        state: state,
                        selection: $chartSelection
                    )
                    .frame(width: plotWidth, height: plotHeight)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: max(plotWidth - (usesBolusRail ? bolusRailWidth + 5 : 0), 1),
                                          height: plotHeight)
                    }
                    .overlay(alignment: .trailing) {
                        if usesBolusRail, let progress = state.bolusProgress {
                            precisionBolusRail(progress)
                                .frame(width: bolusRailWidth, height: plotHeight)
                                .background(Color(uiColor: .systemBackground))
                                .contentShape(Rectangle())
                        }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.top, 3)
                .padding(.bottom, 4)
                .frame(width: panelWidth, height: chartHeight)
                .background { BlackGoldInstrumentPlate(quiet: true, radius: 16, primaryFrame: true) }
            }
        }

        @ViewBuilder var chartInfoButton: some View {
            Button {
                state.isLegendPresented.toggle()
            } label: {
                // styled to match the alarm bell pill in the meal row
                Image(systemName: "info")
                    .font(.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(BlackGoldChrome.text)
                    .frame(width: 32, height: 32)
                    .overlay { BlackGoldRim(shape: Circle()) }
                    .accessibilityLabel(Text("Chart legend"))
            }
            .buttonStyle(.plain)
            .contentShape(Circle())
        }

        @ViewBuilder func mainViewElements(_ geo: GeometryProxy) -> some View {
            // The navigation rail and this bottom zone are ordinary layout siblings.
            // No nested safe-area overlays can cover the TIR or warning row.
            VStack(spacing: 0) {
                ScrollView(.vertical, showsIndicators: false) {
                    dashboardContent(geo)
                        .padding(.top, isForcingLoop ? HomeLayout.refreshIndicatorHeight : 0)
                        .animation(.easeInOut(duration: 0.25), value: isForcingLoop)
                        .background(
                            GeometryReader { g in
                                Color.clear.preference(
                                    key: HomePullOffsetKey.self,
                                    value: g.frame(in: .named("homeScroll")).minY
                                )
                            }
                        )
                }
                .coordinateSpace(name: "homeScroll")
                .scrollBounceBehavior(.always, axes: [.vertical])
                .modifier(HomePullOffsetReader(onChange: handlePullChange))
                .onPreferenceChange(HomePullOffsetKey.self) { handlePullChange($0) }
                .overlay(alignment: .top) { pullToRefreshIndicator }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                bottomControls(usesBolusRail: precisionUsesBolusRail(geo))
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(BlackGoldChrome.text, BlackGoldChrome.mutedText)
            .background { BlackGoldHomeBackdrop() }
            .background(appState.trioBackgroundColor(for: colorScheme))
            .onReceive(
                resolver.resolve(AlertPermissionsChecker.self)!.$notificationsDisabled,
                perform: {
                    if notificationsDisabled != $0 {
                        notificationsDisabled = $0
                        if notificationsDisabled {
                            debug(.alerts, "Notifications are disabled in iOS settings")
                        }
                    }
                }
            )
        }

        @ViewBuilder private func dashboardContent(_ geo: GeometryProxy) -> some View {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    trioBoostWordmark
                    redBoostMessage
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, Self.boostHeaderTopPadding)
                .frame(height: Self.boostHeaderHeight, alignment: .topLeading)
                .background(alignment: .bottomTrailing) {
                    PrecisionHeaderCorner()
                        .frame(width: min(geo.size.width * 0.25, 112),
                               height: Self.boostHeaderHeight - Self.boostHeaderTopPadding + 4)
                        .offset(y: 4)
                }

                ZStack {
                    if let apsManager = state.apsManager, let bluetoothManager = apsManager.bluetoothManager,
                       bluetoothManager.bluetoothAuthorization != .authorized
                    {
                        BluetoothRequiredView()
                    } else {
                        HStack(alignment: .center, spacing: 5) {
                            VStack(spacing: 4) {
                                Text("Pump").font(.system(size: 13, weight: .semibold))
                                pumpView
                            }
                            .frame(maxWidth: .infinity)
                            precisionHeaderDivider

                            glucoseView
                                .frame(width: max(120, (geo.size.width - 48) * 0.43))
                                .padding(.vertical, 7)
                                .layoutPriority(1)

                            precisionHeaderDivider
                            rightHeaderPanel()
                                .frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal, 20)
                    }
                }
                // fixed slot: header state changes never reflow the zones below
                .frame(height: HomeLayout.headerHeight)
                .background {
                    BlackGoldInstrumentPlate(radius: 22, primaryFrame: true)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }

                mealPanel()
                    .frame(height: HomeLayout.mealSlotHeight)
                    .background {
                        BlackGoldInstrumentPlate(quiet: false, radius: 10)
                            .padding(.horizontal, HomeLayout.instrumentRowInset)
                            .padding(.vertical, HomeLayout.metricRowVerticalInset)
                    }
                    // Fades the readout in and out. Keyed on visibility, not on the date: a
                    // scrub step leaves the flag alone, so only the swap animates and the
                    // values inside keep updating unanimated.
                    .animation(ChartSelectionLookup.readoutFade, value: isChartReadoutVisible)
                    .task(id: chartSelection) { await updateChartReadout() }

                mainChart(geo: geo)
            }
            .frame(maxWidth: .infinity)
        }

        private var precisionHeaderDivider: some View {
            Rectangle().fill(BlackGoldChrome.champagne.opacity(0.46))
                .frame(width: 1, height: 83)
                .accessibilityHidden(true)
        }

        @ViewBuilder private var redBoostMessage: some View {
            if let determination = state.enactedAndNonEnactedDeterminations.first,
               let boost = BoostRecordStore.shared.record(deliverAt: determination.deliverAt)?.liveActivityLine(
                   deliveredU: determination.enacted ? determination.smbToDeliver?.doubleValue : nil
               )
            {
                (
                    Text(boost.phase).fontWeight(.semibold).foregroundColor(redBoostPhaseColor(boost))
                        + Text(" · ")
                        + Text(boost.dose).foregroundColor(redBoostDoseColor(boost))
                )
                .font(.system(size: 14, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(boost.phase + " · " + boost.dose))
            }
        }

        private func redBoostPhaseColor(_ boost: LiveActivityAttributes.BoostLine) -> Color {
            // V5 colors are designed for dark backgrounds. Keep the text
            // readable in light mode as well.
            if colorScheme == .light { return .primary }
            switch boost.mealState {
            case "OBSERVING": return Color(red: 1.0, green: 0.757, blue: 0.027)
            case "CONFIRMED": return Color(red: 1.0, green: 0.431, blue: 0.251)
            case "COMMITTED": return Color(red: 1.0, green: 0.596, blue: 0.0)
            case "RECOVERING": return Color(red: 0.149, green: 0.776, blue: 0.855)
            default: return Color(red: 0.471, green: 0.565, blue: 0.612)
            }
        }

        private func redBoostDoseColor(_ boost: LiveActivityAttributes.BoostLine) -> Color {
            if colorScheme == .light { return .primary }
            switch boost.doseTone {
            case .limited: return Color(red: 0.957, green: 0.843, blue: 0.0)
            case .raised: return Color(red: 0.259, green: 0.647, blue: 0.961)
            case .plain: return .primary
            }
        }

        // Compact wordmark in the upper-left brand/message strip.
        private var trioBoostWordmark: some View {
            HStack(spacing: 4) {
                ZStack {
                    ForEach(0..<3) { index in
                        Ellipse()
                            .stroke(BlackGoldChrome.metal(in: colorScheme), lineWidth: 2.4)
                            .frame(width: 12, height: 25)
                            .offset(y: -5)
                            .rotationEffect(.degrees(Double(index) * 120))
                    }
                }
                .frame(width: 31, height: 30)
                .shadow(color: Color.black.opacity(0.5), radius: 1)
                .accessibilityHidden(true)
                Text("Trio")
                    .foregroundStyle(BlackGoldChrome.metal(in: colorScheme))
                Text("Boost")
                    .italic()
                    .foregroundStyle(BlackGoldChrome.metal(in: colorScheme))
                    .shadow(color: Color.black.opacity(0.4), radius: 1)
            }
            .font(.system(size: 27, weight: .bold, design: .default))
            .minimumScaleFactor(0.75)
            .lineLimit(1)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Trio Boost")
        }

        @ViewBuilder func mainView() -> some View {
            GeometryReader { geo in
                mainViewElements(geo)
                    // fixed zones bust beyond XXL; cap dashboard type size
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            // no inline text input here; a stale keyboard inset must never shrink the zone budget
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .onAppear {
                configureView()
            }
            .task {
                await releaseNotesService.load()
            }
            .navigationTitle("Home")
            .navigationBarHidden(true)
            .blur(radius: state.isLoopStatusPresented ? 3 : 0)
            .sheet(isPresented: $state.isLoopStatusPresented) {
                LoopStatusView(state: state)
            }
            .sheet(isPresented: $state.isLegendPresented) {
                ChartLegendView(state: state)
            }
            .sheet(isPresented: $showSnoozeSheet) {
                SnoozeAlertsSheetView(resolver: resolver, isPresented: $showSnoozeSheet)
            }
            .sheet(isPresented: $showReleaseNotes) {
                if let notes = releaseNotesService.notes {
                    ReleaseNotesSheetView(notes: notes) {
                        releaseNotesService.acknowledge()
                    }
                }
            }
            .sheet(isPresented: $showManualGlucose) {
                ManualGlucoseEntryView(units: state.units, isPresented: $showManualGlucose) { amount in
                    state.addManualGlucose(amount)
                }
            }
            // DEVICE SELECTION (pump + CGM)
            .devicePickers(
                showPumpSelection: $showPumpSelection,
                showCGMSelection: $showCGMSelection,
                pendingPump: $pendingPump,
                pendingCGM: $pendingCGM,
                state: state
            )
            .sheet(isPresented: $state.shouldDisplayPumpSetupSheet) {
                if let pumpManager = state.provider.apsManager.pumpManager {
                    PumpConfig.PumpSettingsView(
                        pumpManager: pumpManager,
                        bluetoothManager: state.provider.apsManager.bluetoothManager!,
                        completionDelegate: state,
                        setupDelegate: state
                    )
                } else if let pumpEntry = state.setupPumpEntry {
                    PumpConfig.PumpSetupView(
                        pumpEntry: pumpEntry,
                        pumpInitialSettings: state.pumpInitialSettings,
                        bluetoothManager: state.provider.apsManager.bluetoothManager!,
                        completionDelegate: state,
                        setupDelegate: state
                    )
                }
            }
            // CGM RELATED
            .sheet(isPresented: $state.shouldDisplayCGMSetupSheet) {
                switch state.cgmCurrent.type {
                case .nightscout,
                     .none,
                     .simulator,
                     .xdrip:
                    CGMSettings.CustomCGMOptionsView(
                        resolver: self.resolver,
                        state: state.cgmStateModel,
                        cgmCurrent: state.cgmCurrent,
                        deleteCGM: state.deleteCGM
                    )
                    .environment(settingsSearchHighlight)
                case .plugin:
                    if let fetchGlucoseManager = state.fetchGlucoseManager,
                       let cgmManager = fetchGlucoseManager.cgmManager,
                       state.cgmCurrent.type == fetchGlucoseManager.cgmGlucoseSourceType,
                       state.cgmCurrent.id == fetchGlucoseManager.cgmGlucosePluginId
                    {
                        CGMSettings.CGMSettingsView(
                            cgmManager: cgmManager,
                            bluetoothManager: state.provider.apsManager.bluetoothManager!,
                            unit: state.settingsManager.settings.units,
                            completionDelegate: state
                        )
                    } else {
                        CGMSettings.CGMSetupView(
                            CGMType: state.cgmCurrent,
                            bluetoothManager: state.provider.apsManager.bluetoothManager!,
                            unit: state.settingsManager.settings.units,
                            completionDelegate: state,
                            setupDelegate: state,
                            pluginCGMManager: self.state.pluginCGMManager
                        )
                    }
                }
            }
        }

        /// iOS 26 with UIDesignRequiresCompatibility draws the classic tab bar, not glass;
        /// iOS 27 ignores the key
        private static let designRequiresCompatibility: Bool = {
            if #available(iOS 27.0, *) { return false }
            return Bundle.main.object(forInfoDictionaryKey: "UIDesignRequiresCompatibility") as? Bool ?? false
        }()

        @ViewBuilder func tabBar() -> some View {
            if colorScheme == .dark && UIDevice.current.userInterfaceIdiom == .phone {
                precisionTabBar()
            } else if #available(iOS 26.0, *), !RootView.designRequiresCompatibility {
                modernTabBar()
            } else {
                legacyTabBar()
            }
        }

        /// Reserve an actual, bounded viewport before laying out the custom rail.
        /// Pushed settings screens use the whole viewport and the native back button;
        /// this prevents the last row of any form from being obscured or intercepting taps.
        @ViewBuilder private func precisionTabBar() -> some View {
            GeometryReader { geo in
                let railVisible = selectedTab != 3 || (precisionSettingsRootVisible && settingsPath.isEmpty)
                let railHeight = railVisible ? Self.precisionRailHeight : 0
                VStack(spacing: 0) {
                    TabView(selection: $selectedTab) {
                        NavigationStack { mainView() }
                            .toolbar(.hidden, for: .tabBar)
                            .tabItem { Label("Home", systemImage: "house") }
                            .tag(0)
                        NavigationStack { History.RootView(resolver: resolver) }
                            .toolbar(.hidden, for: .tabBar)
                            .tabItem { Label("History", systemImage: "chart.bar.xaxis") }
                            .tag(1)
                        NavigationStack { Adjustments.RootView(resolver: resolver) }
                            .toolbar(.hidden, for: .tabBar)
                            .tabItem { Label("Adjust", systemImage: "slider.horizontal.3") }
                            .tag(2)
                        NavigationStack(path: $settingsPath) {
                            Settings.RootView(resolver: resolver)
                                .onAppear { precisionSettingsRootVisible = true }
                                .onDisappear { precisionSettingsRootVisible = false }
                        }
                        .toolbar(.hidden, for: .tabBar)
                        .environment(settingsSearchHighlight)
                        .tabItem { Label("Settings", systemImage: "gearshape") }
                        .tag(3)
                    }
                    .toolbar(.hidden, for: .tabBar)
                    .tint(Color.tabBar)
                    .frame(width: geo.size.width, height: max(0, geo.size.height - railHeight))
                    .clipped()
                    .contentShape(Rectangle())

                    if railVisible {
                        precisionNavigationRail
                            .frame(width: geo.size.width, height: railHeight)
                            .clipped()
                            .contentShape(Rectangle())
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                .background {
                    Color.black
                        .overlay(alignment: .bottom) {
                            if railVisible {
                                BlackGoldRibbon()
                                    .rotationEffect(.degrees(180))
                                    .frame(height: max(geo.safeAreaInsets.bottom + 5, 28))
                            }
                        }
                        .ignoresSafeArea(edges: .bottom)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .blur(radius: state.waitForSuggestion ? 8 : 0)
            .onChange(of: selectedTab) {
                if selectedTab != 3, !settingsPath.isEmpty {
                    settingsPath = NavigationPath()
                }
            }
        }

        private var precisionNavigationRail: some View {
            HStack(spacing: 0) {
                precisionTabButton("Home", icon: "house", tag: 0)
                precisionNavDivider
                precisionTabButton("History", icon: "chart.bar.xaxis", tag: 1)
                precisionNavDivider
                treatmentButton
                    .frame(maxWidth: .infinity)
                precisionNavDivider
                precisionTabButton("Adjust", icon: "slider.horizontal.3", tag: 2)
                precisionNavDivider
                precisionTabButton("Settings", icon: "gearshape", tag: 3)
            }
            .frame(height: Self.precisionRailHeight)
            .padding(.horizontal, 7)
            .background {
                ZStack(alignment: .bottom) {
                    Color.black
                    PrecisionBrushedMetal()
                    LinearGradient(colors: [Color.white.opacity(0.055), .clear, Color.white.opacity(0.035)],
                                   startPoint: .top, endPoint: .bottom)
                    PrecisionMetalSheen().opacity(0.75)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .overlay(alignment: .top) {
                Rectangle().fill(BlackGoldChrome.champagne.opacity(0.72)).frame(height: 0.8)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }

        private var precisionNavDivider: some View {
            Rectangle().fill(BlackGoldChrome.champagne.opacity(0.55))
                .frame(width: 0.6, height: 32)
                .accessibilityHidden(true)
        }

        private func precisionTabButton(_ title: LocalizedStringKey, icon: String, tag: Int) -> some View {
            let active = selectedTab == tag
            return Button {
                selectedTab = tag
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: icon)
                        .font(.system(size: 23, weight: .semibold))
                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Capsule()
                        .fill(active ? BlackGoldChrome.gold : Color.clear)
                        .frame(width: 42, height: 2)
                }
                .foregroundStyle(active ? BlackGoldChrome.gold : BlackGoldChrome.text)
                .frame(maxWidth: .infinity, minHeight: 55)
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    if tag == 0, let badge = carbsRequiredBadgeValue {
                        Text(badge)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(3)
                            .background(Color.red, in: Capsule())
                            .offset(x: -1, y: -3)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(active ? .isSelected : [])
        }

        /// Legacy layout on the glass bar: a dead middle slot with the
        /// treatment button overlaid; the slot's selection is swallowed.
        @available(iOS 26.0, *)
        @ViewBuilder private func modernTabBar() -> some View {
            ZStack(alignment: .bottom) {
                TabView(selection: modernTabSelection) {
                    let carbsRequiredBadge: String? = carbsRequiredBadgeValue

                    NavigationStack { mainView() }
                        .toolbarBackground(colorScheme == .dark ? Color.black : Color(.systemBackground), for: .tabBar)
                        .toolbarBackground(.visible, for: .tabBar)
                        .tabItem { Label("Home", systemImage: "house").accessibilityLabel(Text("Main")) }
                        .badge(carbsRequiredBadge).tag(0)

                    NavigationStack { History.RootView(resolver: resolver) }
                        .toolbarBackground(colorScheme == .dark ? Color.black : Color(.systemBackground), for: .tabBar)
                        .toolbarBackground(.visible, for: .tabBar)
                        .tabItem { Label("History", systemImage: "chart.bar.xaxis").accessibilityLabel(Text("History")) }.tag(1)

                    Spacer()
                        // nbsp title + empty image: invisible item that still
                        // holds a full-width slot for the overlaid button
                        .tabItem { Label {
                            Text(String(repeating: "\u{00A0}", count: 12))
                        } icon: {
                            Image(uiImage: UIImage())
                        } }
                        .tag(RootView.treatmentTabTag)

                    NavigationStack { Adjustments.RootView(resolver: resolver) }
                        .toolbarBackground(colorScheme == .dark ? Color.black : Color(.systemBackground), for: .tabBar)
                        .toolbarBackground(.visible, for: .tabBar)
                        .tabItem {
                            Label(
                                "Adjust",
                                systemImage: "slider.horizontal.3"
                            ).accessibilityLabel(Text("Adjustments")) }.tag(2)

                    NavigationStack(path: self.$settingsPath) {
                        Settings.RootView(resolver: resolver) }
                        .toolbarBackground(colorScheme == .dark ? Color.black : Color(.systemBackground), for: .tabBar)
                        .toolbarBackground(.visible, for: .tabBar)
                        .environment(settingsSearchHighlight)
                        .tabItem { Label(
                            "Settings",
                            systemImage: "gear"
                        ).accessibilityLabel(Text("Settings")) }.tag(3)
                }
                .tint(Color.tabBar)

                // fixed distance from the physical screen bottom; immune to
                // safe-area changes (keyboard, accessories)
                GeometryReader { geo in
                    if colorScheme == .dark,
                       UIDevice.current.userInterfaceIdiom == .phone,
                       geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing == 0
                    {
                        let barWidth = max(geo.size.width - 32, 1)
                        let slotWidth = barWidth / 5
                        let selectedSlot = selectedTab < 2 ? selectedTab : selectedTab + 1
                        BlackGoldRim(shape: PrecisionBezel(cut: 10))
                            .frame(width: barWidth, height: 62)
                            .position(x: geo.size.width / 2, y: geo.size.height - 52)
                        if (0...4).contains(selectedSlot) {
                            BlackGoldRim(shape: PrecisionBezel(cut: 8), intensity: 0.85)
                                .frame(width: max(slotWidth - 7, 1), height: 53)
                                .position(x: 16 + (CGFloat(selectedSlot) + 0.5) * slotWidth, y: geo.size.height - 52)
                        }
                        BlackGoldRibbon()
                            .rotationEffect(.degrees(180))
                            .frame(width: geo.size.width, height: 34)
                            .position(x: geo.size.width / 2, y: geo.size.height - 10)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    treatmentButton
                        .position(treatmentButtonPosition(in: geo))
                }
                .ignoresSafeArea(.all, edges: .bottom)
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .blur(radius: state.waitForSuggestion ? 8 : 0)
            .onChange(of: selectedTab) {
                if selectedTab != 3, !settingsPath.isEmpty {
                    settingsPath = NavigationPath()
                }
            }
        }

        /// System bars laid out vertically (the tab bar on iPhone Duo) add side safe-area
        /// insets instead of a bottom one; the button then takes the rail's dead slot
        /// rather than floating over the content. Trio's iPhone layout is otherwise
        /// portrait-only, so other iPhones have no side insets and keep the bottom bar.
        private func treatmentButtonPosition(in geo: GeometryProxy) -> CGPoint {
            let insets = geo.safeAreaInsets
            guard UIDevice.current.userInterfaceIdiom == .phone, insets.leading + insets.trailing > 0 else {
                return CGPoint(x: geo.size.width / 2, y: geo.size.height - 52)
            }
            // rail centre is 48 pt in from the screen edge, the dead slot 156 pt up
            let x = insets.trailing > 0 ? geo.size.width + insets.trailing - 48 : 48 - insets.leading
            return CGPoint(x: x, y: geo.size.height - 156)
        }

        private var modernTabSelection: Binding<Int> {
            Binding(
                get: { selectedTab },
                set: { newValue in
                    if newValue == RootView.treatmentTabTag {
                        let previous = selectedTab
                        selectedTab = newValue
                        DispatchQueue.main.async {
                            selectedTab = previous
                        }
                    } else {
                        selectedTab = newValue
                    }
                }
            )
        }

        private var treatmentButton: some View {
            ZStack {
                PrecisionBezel(cut: 12)
                    .fill(BlackGoldChrome.buttonMetal)
                    .overlay {
                        GeometryReader { geo in
                            let w = geo.size.width
                            let h = geo.size.height
                            Path { path in
                                path.move(to: .zero)
                                path.addLine(to: CGPoint(x: w, y: 0))
                                path.addLine(to: CGPoint(x: w / 2, y: h / 2))
                                path.closeSubpath()
                            }.fill(BlackGoldChrome.highlight.opacity(0.6))
                            Path { path in
                                path.move(to: CGPoint(x: w, y: 0))
                                path.addLine(to: CGPoint(x: w, y: h))
                                path.addLine(to: CGPoint(x: w / 2, y: h / 2))
                                path.closeSubpath()
                            }.fill(BlackGoldChrome.bronze.opacity(0.65))
                            Path { path in
                                path.move(to: CGPoint(x: 0, y: h))
                                path.addLine(to: CGPoint(x: w, y: h))
                                path.addLine(to: CGPoint(x: w / 2, y: h / 2))
                                path.closeSubpath()
                            }.fill(BlackGoldChrome.ember.opacity(0.48))
                        }
                        .clipShape(PrecisionBezel(cut: 12))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                    .overlay {
                        PrecisionBrushedMetal(gold: true)
                            .clipShape(PrecisionBezel(cut: 12))
                    }
                    .overlay {
                        PrecisionBezel(cut: 12).inset(by: 3)
                            .strokeBorder(BlackGoldChrome.highlight, lineWidth: 0.9)
                        BlackGoldRim(shape: PrecisionBezel(cut: 12))
                    }
                    .frame(width: 53, height: 47)
                    .shadow(color: Color.black.opacity(0.65), radius: 2, y: 1)
                Image(systemName: "plus")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(colorScheme == .dark ? BlackGoldChrome.text : BlackGoldChrome.charcoal)
                    .shadow(color: .black.opacity(0.7), radius: 1)
            }
                .frame(width: 57, height: 55)
                .padding(.horizontal, 3)
                .contentShape(Rectangle())
                .onTapGesture {
                    state.showModal(for: .treatmentView)
                }
                .onLongPressGesture(minimumDuration: 0.5) {
                    guard state.enableQuickPickTreatments else { return }
                    let impactHeavy = UIImpactFeedbackGenerator(style: .heavy)
                    impactHeavy.impactOccurred()
                    Task {
                        await state.loadQuickPickTreatmentSuggestions()
                        if state.quickPickBolusSuggestions.isEmpty, state.quickPickCarbSuggestions.isEmpty {
                            showQuickPickTreatmentsNoHistory = true
                        } else {
                            showQuickPickTreatmentsPicker = true
                        }
                    }
                }
                .accessibilityLabel(Text("Add Treatment"))
                .accessibilityAddTraits(.isButton)
                // the tap/long-press gestures are invisible to VoiceOver; expose both
                .accessibilityAction {
                    state.showModal(for: .treatmentView)
                }
                .accessibilityAction(named: Text("Quick Pick Treatments")) {
                    guard state.enableQuickPickTreatments else { return }
                    Task {
                        await state.loadQuickPickTreatmentSuggestions()
                        if state.quickPickBolusSuggestions.isEmpty, state.quickPickCarbSuggestions.isEmpty {
                            showQuickPickTreatmentsNoHistory = true
                        } else {
                            showQuickPickTreatmentsPicker = true
                        }
                    }
                }
        }

        private var carbsRequiredBadgeValue: String? {
            guard let carbsRequired = state.enactedAndNonEnactedDeterminations.first?.carbsRequired,
                  state.showCarbsRequiredBadge
            else {
                return nil
            }
            let carbsRequiredDecimal = Decimal(carbsRequired)
            if carbsRequiredDecimal > state.settingsManager.settings.carbsRequiredThreshold {
                let numberAsNSNumber = NSDecimalNumber(decimal: carbsRequiredDecimal)
                return (Formatter.decimalFormatterWithTwoFractionDigits.string(from: numberAsNSNumber) ?? "") + " g"
            }
            return nil
        }

        @ViewBuilder private func legacyTabBar() -> some View {
            ZStack(alignment: .bottom) {
                TabView(selection: $selectedTab) {
                    let carbsRequiredBadge: String? = {
                        guard let carbsRequired = state.enactedAndNonEnactedDeterminations.first?.carbsRequired,
                              state.showCarbsRequiredBadge
                        else {
                            return nil
                        }
                        let carbsRequiredDecimal = Decimal(carbsRequired)
                        if carbsRequiredDecimal > state.settingsManager.settings.carbsRequiredThreshold {
                            let numberAsNSNumber = NSDecimalNumber(decimal: carbsRequiredDecimal)
                            return (Formatter.decimalFormatterWithTwoFractionDigits.string(from: numberAsNSNumber) ?? "") + " g"
                        }
                        return nil
                    }()

                    NavigationStack { mainView() }
                        .tabItem { Label("Home", systemImage: "house") }
                        .badge(carbsRequiredBadge).tag(0)

                    NavigationStack { History.RootView(resolver: resolver) }
                        .tabItem { Label("History", systemImage: "chart.bar.xaxis") }.tag(1)

                    Spacer()

                    NavigationStack { Adjustments.RootView(resolver: resolver) }
                        .tabItem {
                            Label(
                                "Adjustments",
                                systemImage: "slider.horizontal.2.gobackward"
                            ) }.tag(2)

                    NavigationStack(path: self.$settingsPath) {
                        Settings.RootView(resolver: resolver) }
                        .environment(settingsSearchHighlight)
                        .tabItem { Label(
                            "Settings",
                            systemImage: "gear"
                        ) }.tag(3)
                }
                .tint(Color.tabBar)

                treatmentButton
            }.ignoresSafeArea(.keyboard, edges: .bottom).blur(radius: state.waitForSuggestion ? 8 : 0)
                .onChange(of: selectedTab) {
                    // reset only when leaving Settings; programmatic pushes survive the switch
                    if selectedTab != 3, !settingsPath.isEmpty {
                        settingsPath = NavigationPath()
                    }
                }
        }

        var body: some View {
            ZStack(alignment: .center) {
                tabBar()

                if state.waitForSuggestion {
                    CustomProgressView(text: String(localized: "Updating IOB...", comment: "Progress text when updating IOB"))
                }
            }
            .sheet(isPresented: $showQuickPickTreatmentsPicker) {
                QuickPickTreatmentsView(
                    bolusSuggestions: state.quickPickBolusSuggestions,
                    carbSuggestions: state.quickPickCarbSuggestions,
                    onEnact: { bolusAmount, carbAmount in
                        await state.enactQuickPickTreatment(bolusAmount: bolusAmount, carbAmount: carbAmount)
                    },
                    isPresented: $showQuickPickTreatmentsPicker
                )
            }
            .alert(
                String(
                    localized: "No treatment history yet",
                    comment: "Alert title when no quick-pick treatments history exists"
                ),
                isPresented: $showQuickPickTreatmentsNoHistory
            ) {
                Button(String(localized: "OK"), role: .cancel) {}
            } message: {
                Text(String(
                    localized: "Quick-Pick Treatments learns from your manual boluses and carb entries over time. Once you've logged a few, it will suggest amounts based on what you typically enter at this time of day.",
                    comment: "Alert body explaining that quick-pick treatments history is empty"
                ))
            }
        }
    }
}

