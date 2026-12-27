import HealthKit
import LoopKit
import LoopKitUI
import SwiftUI
import Swinject
import UIKit

extension Settings {
    struct VersionInfo: Equatable {
        var latestVersion: String?
        var isUpdateAvailable: Bool
        var isBlacklisted: Bool
        var latestDevVersion: String?
        var isDevUpdateAvailable: Bool
    }

    struct RootView: BaseView {
        let resolver: Resolver
        @StateObject var state = StateModel()

        @State private var searchText: String = ""
        @State var hintDetent = PresentationDetent.large
        @State private var hintPayload: HintPayload?

        private struct HintPayload: Identifiable {
            let id = UUID()
            let label: String
            let content: AnyView
        }

        private var shouldDisplayHintBinding: Binding<Bool> {
            Binding(
                get: { hintPayload != nil },
                set: { newValue in
                    if !newValue {
                        hintPayload = nil
                    } else if hintPayload == nil {
                        hintPayload = HintPayload(label: "", content: AnyView(EmptyView()))
                    }
                }
            )
        }

        @State private var versionInfo = VersionInfo(
            latestVersion: nil,
            isUpdateAvailable: false,
            isBlacklisted: false,
            latestDevVersion: nil,
            isDevUpdateAvailable: false
        )
        @State private var dosingModeDisabled = true
        @State private var showCopiedToast = false
        @ObservedObject private var releaseNotesService = ReleaseNotesService.shared

        @Environment(\.colorScheme) var colorScheme
        @EnvironmentObject var appIcons: Icons
        @Environment(AppState.self) var appState
        @Environment(SettingsSearchHighlight.self) var searchHighlight

        private var filteredItems: [FilteredSettingItem] {
            SettingItems.filteredItems(searchText: searchText)
        }

        @ViewBuilder var versionInfoView: some View {
            VStack(alignment: .leading, spacing: 4) {
                // Main version info
                if let version = versionInfo.latestVersion {
                    let updateColor: Color = versionInfo.isUpdateAvailable ? .orange : .green
                    let versionIconName = versionInfo
                        .isUpdateAvailable ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"

                    HStack {
                        Text("Latest version: \(version)")
                            .font(.footnote)
                            .foregroundColor(updateColor)
                        Image(systemName: versionIconName)
                            .foregroundColor(updateColor)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Latest version: \(version), " + (
                        versionInfo.isUpdateAvailable
                            ? String(localized: "update available", comment: "Accessibility: version status")
                            : String(localized: "up to date", comment: "Accessibility: version status")
                    )))
                    if versionInfo.isBlacklisted {
                        HStack {
                            Text("Warning: Known issues. Update now.")
                                .font(.footnote)
                                .foregroundColor(.red)
                            Image(systemName: "exclamationmark.octagon.fill")
                                .foregroundColor(.red)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } else {
                    Text("Latest version: Fetching...")
                        .font(.footnote)
                        .foregroundColor(BlackGoldChrome.mutedText)
                }

                // Show latest dev version on any branch except main
                let buildDetails = BuildDetails.shared
                if buildDetails.trioBranch != "main" {
                    if let devVersion = versionInfo.latestDevVersion {
                        let devUpdateColor: Color = versionInfo.isDevUpdateAvailable ? .orange : .secondary
                        let devVersionIconName = versionInfo.isDevUpdateAvailable ? "arrow.up.circle.fill" : "hammer.fill"

                        HStack {
                            Text("Latest dev: \(devVersion)")
                                .font(.footnote)
                                .foregroundColor(devUpdateColor)
                            Image(systemName: devVersionIconName)
                                .font(.footnote)
                                .foregroundColor(devUpdateColor)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("Latest dev: \(devVersion), " + (
                            versionInfo.isDevUpdateAvailable
                                ? String(localized: "update available", comment: "Accessibility: version status")
                                : String(localized: "up to date", comment: "Accessibility: version status")
                        )))
                    } else {
                        Text("Latest dev: Fetching...")
                            .font(.footnote)
                            .foregroundColor(BlackGoldChrome.mutedText)
                    }
                }
            }
        }

        private func copyVersionInfo(_ text: String) {
            UIPasteboard.general.string = text
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation { showCopiedToast = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                withAnimation { showCopiedToast = false }
            }
        }

        var body: some View {
            List {
                if searchText.isEmpty {
                    let buildDetails = BuildDetails.shared

                    /// The current development version of the app.
                    ///
                    /// Follows a semantic pattern where release versions are like `0.5.0`, and
                    /// development versions increment with a fourth component (e.g., `0.5.0.1`, `0.5.0.2`)
                    /// after the base release. For example:
                    /// - After release `0.5.0` → `0.5.0`
                    /// - First dev push → `0.5.0.1`
                    /// - Next dev push → `0.5.0.2`
                    /// - Next release `0.6.0` → `0.6.0`
                    /// - Next dev push → `0.6.0.1`
                    ///
                    /// If the dev version is unavailable, `"unknown"` is returned.
                    let devVersion = Bundle.main.appDevVersion ?? "unknown"

                    let buildNumber = Bundle.main.buildVersionNumber ?? String(localized: "Unknown")

                    Section(
                        header: HStack(spacing: 4) {
                            Button {
                                copyVersionInfo(
                                    "Trio v\(devVersion) (\(buildNumber)) Boost \(BoostVersion.synced) \(buildDetails.branchAndSha)"
                                )
                            } label: {
                                Image(systemName: "doc.on.doc.fill")
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Copy version information"))
                            Text("BRANCH: \(buildDetails.branchAndSha)")
                        }.textCase(nil),
                        content: {
                            NavigationLink(destination: SubmodulesView(buildDetails: buildDetails)) {
                                HStack {
                                    appIcons.appIcon.image
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 50, height: 50)
                                        .cornerRadius(10)
                                        .padding(.trailing, 10)
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("Trio v\(devVersion) (\(buildNumber))")
                                            .font(.headline)
                                        Text(verbatim: "Boost \(BoostVersion.synced)")
                                            .font(.footnote)
                                            .foregroundColor(BlackGoldChrome.mutedText)
                                        if let expirationDate = buildDetails.calculateExpirationDate() {
                                            let formattedDate = DateFormatter.localizedString(
                                                from: expirationDate,
                                                dateStyle: .medium,
                                                timeStyle: .none
                                            )
                                            Text("\(buildDetails.expirationHeaderString): \(formattedDate)")
                                                .font(.footnote)
                                                .foregroundColor(BlackGoldChrome.mutedText)
                                        } else {
                                            Text("Simulator Build has no expiry")
                                                .font(.footnote)
                                                .foregroundColor(BlackGoldChrome.mutedText)
                                        }

                                        versionInfoView
                                    }
                                }
                            }
                        }
                    ).listRowBackground(PrecisionSettingsRow())

                    let miniHintTextColorForDisabled: Color = colorScheme == .dark ? .orange : .accentColor
                    let miniHintTextColor: Color = dosingModeDisabled ? miniHintTextColorForDisabled : .secondary
                    Section(
                        header: Text("Automated Insulin Delivery").foregroundStyle(BlackGoldChrome.mutedText),
                        content: {
                            VStack {
                                Picker(
                                    selection: $state.dosingMode,
                                    label: Text("Dosing Mode")
                                ) {
                                    ForEach(DosingMode.userSelectable) { mode in
                                        Text(mode.displayName).tag(mode)
                                    }
                                }
                                .padding(.top)
                                .disabled(dosingModeDisabled)

                                HStack(alignment: .center) {
                                    Text(
                                        dosingModeDisabled ?
                                            String(localized: "Add a CGM and pump to enable automated insulin delivery") :
                                            state.dosingMode.miniHint
                                    )
                                    .font(.footnote)
                                    .foregroundColor(miniHintTextColor)
                                    .lineLimit(nil)
                                    Spacer()
                                    Button(
                                        action: {
                                            hintPayload = HintPayload(
                                                label: String(localized: "Dosing Mode"),
                                                content: AnyView(
                                                    VStack(alignment: .leading, spacing: 10) {
                                                        Text(
                                                            "Dosing Mode decides how much of Trio's insulin dosing decision is actually sent to your pump. Every mode still needs an active CGM sensor session and a connected pump."
                                                        )
                                                        ForEach(DosingMode.userSelectable) { mode in
                                                            VStack(alignment: .leading, spacing: 5) {
                                                                Label(mode.displayName, systemImage: mode.icon)
                                                                    .bold()
                                                                Text(mode.description)
                                                            }
                                                        }
                                                    }
                                                )
                                            )
                                        },
                                        label: {
                                            HStack {
                                                Image(systemName: "questionmark.circle")
                                            }
                                        }
                                    ).buttonStyle(BorderlessButtonStyle())
                                }.padding(.top)
                            }.padding(.bottom)
                        }
                    )
                    .listRowBackground(PrecisionSettingsRow())
                    .settingsSearchTarget(label: String(localized: "Dosing Mode"))
                    .onAppear {
                        dosingModeDisabled = !state.hasCgmAndPump()
                    }

                    Section(
                        header: Text("Trio Configuration").foregroundStyle(BlackGoldChrome.mutedText),
                        content: {
                            ForEach(SettingItems.trioConfig) { item in
                                PrecisionMenuLabel(title: Text(LocalizedStringKey(item.title)), screen: item.view)
                                    .navigationLink(to: item.view, from: self)
                            }
                        }
                    )
                    .listRowBackground(PrecisionSettingsRow())

                    Section(
                        content: {
                            NavigationLink(destination: ReportProblemView(state: state)) {
                                Text("Report a Problem")
                            }
                            ReportLinkRow(title: "Ask on Discord", url: "https://discord.triodocs.org")
                            ReportLinkRow(title: "Ask on Facebook", url: "https://facebook.triodocs.org")
                        },
                        header: { Text("Support & Community").foregroundStyle(BlackGoldChrome.mutedText) }
                    ).listRowBackground(PrecisionSettingsRow())

                    if !releaseNotesService.releases.isEmpty {
                        Section(
                            header: Text("Release Notes").foregroundStyle(BlackGoldChrome.mutedText),
                            content: {
                                if let current = releaseNotesService.notes {
                                    NavigationLink(destination: ReleaseNotesDetailView(notes: current)) {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(current.name)
                                                    .foregroundColor(BlackGoldChrome.text)

                                                Text(
                                                    "Current release",
                                                    comment: "Marks the release notes entry matching the running build"
                                                )
                                                .font(.caption)
                                                .foregroundColor(BlackGoldChrome.mutedText)
                                            }

                                            Spacer()

                                            Text(current.publishedDateString)
                                                .font(.caption)
                                                .foregroundColor(BlackGoldChrome.mutedText)
                                        }
                                    }
                                }

                                if !releaseNotesService.previousReleases.isEmpty {
                                    NavigationLink(
                                        destination: ReleaseNotesListView(releases: releaseNotesService.previousReleases)
                                    ) {
                                        Text("Release Notes")
                                            .foregroundColor(BlackGoldChrome.text)
                                    }
                                }
                            }
                        ).listRowBackground(PrecisionSettingsRow())
                    }

                    Section(
                        header: Text("Trio Backup").foregroundStyle(BlackGoldChrome.mutedText),
                        content: {
                            Text(String(
                                localized: "Export Settings",
                                comment: "Export Settings menu item in Trio Settings Root View"
                            ))
                                .navigationLink(to: .settingsExport, from: self)
                        }
                    ).listRowBackground(PrecisionSettingsRow())

                } else {
                    Section(
                        header: Text("Search Results").foregroundStyle(BlackGoldChrome.mutedText),
                        content: {
                            if filteredItems.isNotEmpty {
                                ForEach(filteredItems) { filteredItem in
                                    NavigationLink(value: SearchResultTarget(
                                        screen: filteredItem.settingItem.view,
                                        scrollLabel: filteredItem.scrollLabel.localized
                                    )) {
                                        VStack(alignment: .leading) {
                                            Text(filteredItem.matchedContent.localized).bold()
                                            if let path = filteredItem.settingItem.path {
                                                Text(path.map(\.localized).joined(separator: " > "))
                                                    .font(.caption)
                                                    .foregroundColor(BlackGoldChrome.mutedText)
                                            }
                                        }
                                    }
                                }
                            } else {
                                Text("No settings matching your search query")
                                    +
                                    Text(" »\(searchText)« ").bold()
                                    +
                                    Text("found.")
                            }
                        }
                    ).listRowBackground(PrecisionSettingsRow())
                }
            }
            .overlay(alignment: .bottom) {
                if showCopiedToast {
                    Label("Copied", systemImage: "checkmark.circle.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 32)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .foregroundStyle(BlackGoldChrome.text, BlackGoldChrome.mutedText)
            .contentMargins(.bottom, 20, for: .scrollContent)
            .scrollContentBackground(.hidden).background {
            if colorScheme == .dark {
                PrecisionSettingsBackdrop()
            } else {
                appState.trioBackgroundColor(for: colorScheme)
            }
        }
            .sheet(item: $hintPayload) { payload in
                SettingInputHintView(
                    hintDetent: $hintDetent,
                    shouldDisplayHint: shouldDisplayHintBinding,
                    hintLabel: payload.label,
                    hintText: payload.content,
                    sheetTitle: String(localized: "Help", comment: "Help sheet title")
                )
            }
            .onAppear(perform: configureView)
            .task {
                await releaseNotesService.load()
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.automatic)
            .toolbarBackground(colorScheme == .dark ? Color.black : Color(.systemBackground), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(
                        action: {
                            if let url = URL(string: "https://triodocs.org/") {
                                UIApplication.shared.open(url)
                            }
                        },
                        label: {
                            HStack {
                                Text("Trio Docs")
                                Image(systemName: "questionmark.circle")
                            }
                        }
                    )
                }
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always))
            .navigationDestination(for: SearchResultTarget.self) { target in
                state.view(for: target.screen)
                    .onAppear {
                        searchHighlight.highlightedSetting = target.scrollLabel
                    }
            }
            .screenNavigation(self)
            .onAppear {
                Task { @MainActor in
                    let (_, latestVersion, isNewer, isBlacklisted) = await AppVersionChecker.shared.refreshVersionInfo()
                    versionInfo.latestVersion = latestVersion
                    versionInfo.isUpdateAvailable = isNewer
                    versionInfo.isBlacklisted = isBlacklisted

                    // Fetch dev version if not on main branch
                    let buildDetails = BuildDetails.shared
                    if buildDetails.trioBranch != "main" {
                        let (devVersion, isDevNewer) = await AppVersionChecker.shared.checkForNewDevVersion()
                        versionInfo.latestDevVersion = devVersion
                        versionInfo.isDevUpdateAvailable = isDevNewer
                    }
                }
            }
        }
    }
}
