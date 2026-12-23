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
        static let treatmentTabTag = 4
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

        @ViewBuilder func mainChart(geo: GeometryProxy) -> some View {
            // the chart is the only flexible zone: it takes what the fixed slots leave over
            let availableHeight = max(
                geo.size.height - 76 - HomeLayout.headerHeight - HomeLayout.mealSlotHeight - HomeLayout.bottomZoneHeight + (HomeLayout.bottomPanelHeight - darkFireAdjustmentHeight) + (HomeLayout.statsBannerHeight - darkFireStatsHeight),
                HomeLayout.chartMinHeight
            )
            let panelWidth = max(geo.size.width - 16, 1)
            let chartHeight = min(availableHeight, panelWidth * 0.80)
            let radius = min(panelWidth, chartHeight) / 2
            let verticalInset = max(30, radius * 0.18 + 8)
            let horizontalInset = max(52, radius * 0.44 + 8)
            let innerWidth = max(panelWidth - 2 * horizontalInset, 1)
            let innerHeight = max(chartHeight - 2 * verticalInset, 1)

            ZStack {
                MainChartView(
                    geo: geo,
                    chartHeight: innerHeight,
                    availableWidth: innerWidth,
                    units: state.units,
                    highGlucose: state.highGlucose,
                    lowGlucose: state.lowGlucose,
                    currentGlucoseTarget: state.currentGlucoseTarget,
                    glucoseColorScheme: state.glucoseColorScheme,
                    displayXgridLines: state.displayXgridLines,
                    displayYgridLines: state.displayYgridLines,
                    showGlucosePeaks: state.showGlucosePeaks,
                    thresholdLines: state.thresholdLines,
                    state: state,
                    selection: $chartSelection
                )
            }

            .frame(width: max(geo.size.width - 16, 1), height: chartHeight)
            .modifier(DarkFireWidgetGlass(shape: Capsule(), chartFlames: true))
            .overlay(alignment: .trailing) {
                chartInfoButton
            }
            .overlay(alignment: .top) {
                if let profileName = state.activeTherapyProfileName {
                    HStack(spacing: 3) {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 11, weight: .semibold))
                        Text(profileName)
                            .font(.system(size: 13, weight: .semibold))
                            .fontDesign(.rounded)
                            .lineLimit(1)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .glassMaterialFill(Capsule())
                    .frame(height: chartHeight * 0.10)
                    .padding(.horizontal, horizontalInset)
                    .padding(.top, 2)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Active profile \(profileName)"))
                }
            }
        }

        @ViewBuilder private var chartInfoButton: some View {
            Button {
                state.isLegendPresented.toggle()
            } label: {
                // styled to match the alarm bell pill in the meal row
                Image(systemName: "info")
                    .font(.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .frame(width: 32, height: 32)
                    .overlay(
                        Circle()
                            .stroke(Color.primary.opacity(0.4), lineWidth: 2)
                    )
                    .accessibilityLabel(Text("Chart legend"))
            }
            .buttonStyle(.plain)
            .contentShape(Circle())
            .padding(.trailing, 10)
        }

        @ViewBuilder func mainViewElements(_ geo: GeometryProxy) -> some View {
            // viewport-sized content: rubber-bands for the pull-down, never scrolls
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
            // safe-area anchor: the tab bar can never cover the bottom controls
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomControls()
            }
            .background(DarkFireAmbientBackground())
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

        @ViewBuilder private var darkFireBoostMessage: some View {
            if let determination = state.enactedAndNonEnactedDeterminations.first,
               let boost = BoostRecordStore.shared.record(deliverAt: determination.deliverAt)?.liveActivityLine(
                   deliveredU: determination.enacted ? determination.smbToDeliver?.doubleValue : nil
               )
            {
                (
                    Text(boost.phase).fontWeight(.semibold).foregroundColor(darkFirePhaseColor(boost))
                        + Text(" · ")
                        + Text(boost.dose).foregroundColor(darkFireDoseColor(boost))
                )
                .font(.system(size: 13))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .accessibilityLabel(Text(boost.phase + " · " + boost.dose))
            }
        }

        private func darkFirePhaseColor(_ boost: LiveActivityAttributes.BoostLine) -> Color {
            switch boost.mealState {
            case "OBSERVING": return Color(red: 1.0, green: 0.757, blue: 0.027)
            case "CONFIRMED": return Color(red: 1.0, green: 0.431, blue: 0.251)
            case "COMMITTED": return Color(red: 1.0, green: 0.596, blue: 0.0)
            case "RECOVERING": return Color(red: 0.149, green: 0.776, blue: 0.855)
            default: return Color(red: 0.471, green: 0.565, blue: 0.612)
            }
        }

        private func darkFireDoseColor(_ boost: LiveActivityAttributes.BoostLine) -> Color {
            switch boost.doseTone {
            case .limited: return Color(red: 0.957, green: 0.843, blue: 0.0)
            case .raised: return Color(red: 0.259, green: 0.647, blue: 0.961)
            case .plain: return .primary
            }
        }

        private var darkFireLogo: some View {
            HStack(spacing: 7) {
                LiquidFireFlame(size: 29)

                HStack(spacing: 3) {
                    Text("Trio")
                        .foregroundStyle(Color.primary)
                    Text("Boost")
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(red: 1, green: 0.25, blue: 0.12), Color.red],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: .red.opacity(0.65), radius: 5)
                }
                .font(.system(size: 26, weight: .semibold))
                .tracking(-0.5)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

                Spacer(minLength: 8)
                alarmsPill
            }
            .padding(.horizontal, 20)
            .frame(height: 52)
        }

        @ViewBuilder private func dashboardContent(_ geo: GeometryProxy) -> some View {
            VStack(spacing: 0) {
                darkFireLogo
                darkFireBoostMessage
                    .frame(height: 24)
                ZStack {
                    if let apsManager = state.apsManager, let bluetoothManager = apsManager.bluetoothManager,
                       bluetoothManager.bluetoothAuthorization != .authorized
                    {
                        BluetoothRequiredView()
                    } else {
                        VStack(spacing: 10) {
                            HStack(alignment: .center, spacing: 10) {
                                pumpView
                                    .frame(maxWidth: .infinity)
                                rightHeaderPanel()
                                    .frame(maxWidth: .infinity)
                            }
                            glucoseView
                                .frame(maxWidth: 280)
                        }
                        .padding(.horizontal, 16)
                    }
                }
                // fixed slot: header state changes never reflow the zones below
                .frame(height: HomeLayout.headerHeight)

                mealPanel()
                    .frame(height: HomeLayout.mealSlotHeight)
                    // Fades the readout in and out. Keyed on visibility, not on the date: a
                    // scrub step leaves the flag alone, so only the swap animates and the
                    // values inside keep updating unanimated.
                    .animation(ChartSelectionLookup.readoutFade, value: isChartReadoutVisible)
                    .task(id: chartSelection) { await updateChartReadout() }

                mainChart(geo: geo)
            }
            .frame(maxWidth: .infinity)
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
            if #available(iOS 26.0, *), !RootView.designRequiresCompatibility {
                modernTabBar()
            } else {
                legacyTabBar()
            }
        }

        /// Legacy layout on the glass bar: a dead middle slot with the
        /// treatment button overlaid; the slot's selection is swallowed.
        @available(iOS 26.0, *)
        @ViewBuilder private func modernTabBar() -> some View {
            ZStack(alignment: .bottom) {
                TabView(selection: modernTabSelection) {
                    let carbsRequiredBadge: String? = carbsRequiredBadgeValue

                    NavigationStack { mainView() }
                        .tabItem { Label("Home", systemImage: "house.fill").accessibilityLabel(Text("Main")) }
                        .badge(carbsRequiredBadge).tag(0)

                    NavigationStack { History.RootView(resolver: resolver) }
                        .tabItem { Label("History", systemImage: historySFSymbol).accessibilityLabel(Text("History")) }.tag(1)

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
                        .tabItem {
                            Label(
                                "Adjust",
                                systemImage: "slider.horizontal.2.gobackward"
                            ).accessibilityLabel(Text("Adjustments")) }.tag(2)

                    NavigationStack(path: self.$settingsPath) {
                        Settings.RootView(resolver: resolver) }
                        .environment(settingsSearchHighlight)
                        .tabItem { Label(
                            "Settings",
                            systemImage: "gear"
                        ).accessibilityLabel(Text("Settings")) }.tag(3)
                }
                .tint(Color(red: 1.0, green: 0.188, blue: 0.125))

                // fixed distance from the physical screen bottom; immune to
                // safe-area changes (keyboard, accessories)
                GeometryReader { geo in
                    if colorScheme == .dark &&
                        UIDevice.current.userInterfaceIdiom == .phone &&
                        geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing == 0 {
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color(red: 1, green: 0.96, blue: 0.55),
                                        Color(red: 1, green: 0.65, blue: 0.02),
                                        Color(red: 1, green: 0.20, blue: 0.01),
                                        Color.red
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                lineWidth: 1.8
                            )
                            .shadow(color: .orange.opacity(0.65), radius: 4)
                            .shadow(color: .red.opacity(0.85), radius: 9)
                            .frame(width: max(geo.size.width - 32, 1), height: 62)
                            .position(x: geo.size.width / 2, y: geo.size.height - 52)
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
            Image(systemName: "plus")
                .font(.system(size: 27, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 54, height: 54)
                .background {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(red: 0.65, green: 0.03, blue: 0),
                                    Color(red: 1, green: 0.18, blue: 0),
                                    Color(red: 1, green: 0.55, blue: 0.02)
                                ],
                                center: .center,
                                startRadius: 4,
                                endRadius: 29
                            )
                        )
                }
                .overlay {
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [.yellow, .orange, .red],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.8
                        )
                }
                .shadow(color: .red.opacity(0.85), radius: 8)
                .shadow(color: .orange.opacity(0.45), radius: 4)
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
                        .tabItem { Label("Home", systemImage: "house.fill") }
                        .badge(carbsRequiredBadge).tag(0)

                    NavigationStack { History.RootView(resolver: resolver) }
                        .tabItem { Label("History", systemImage: historySFSymbol) }.tag(1)

                    Spacer()

                    NavigationStack { Adjustments.RootView(resolver: resolver) }
                        .tabItem {
                            Label(
                                "Adjust",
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
                .tint(Color(red: 1.0, green: 0.188, blue: 0.125))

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
