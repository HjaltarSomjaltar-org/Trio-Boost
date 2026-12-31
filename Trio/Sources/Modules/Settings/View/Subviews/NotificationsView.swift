//
//  FeatureSettingsView.swift
//  Trio
//
//  Created by Deniz Cengiz on 26.07.24.
//
import Foundation
import LoopKitUI
import SwiftUI
import Swinject

struct NotificationsView: BaseView {
    let resolver: Resolver

    @ObservedObject var state: Settings.StateModel
    @State var notificationsDisabled = false
    @State var showAlert = false
    @State private var showSnoozeSheet = false
    @State private var shouldDisplayHint: Bool = false
    @State var hintDetent = PresentationDetent.large
    @State var selectedVerboseHint: AnyView? = AnyView(
        VStack(alignment: .leading, spacing: 10) {
            Text("Notifications give you important Trio information without requiring you to open the app.")
            Text(
                "Keep these turned ON in your phone’s settings to ensure you receive Trio Notifications, Critical Alerts, and Time Sensitive Notifications."
            )
        }
    )
    @State var hintLabel: String? = String(localized: "Manage iOS Preferences")

    @Environment(\.colorScheme) var colorScheme
    @Environment(AppState.self) var appState

    var body: some View {
        List {
            Section(
                header: Text("Mute Trio Alarms").foregroundStyle(BlackGoldChrome.mutedText),
                content: {
                    VStack {
                        Button {
                            showSnoozeSheet = true
                        } label: {
                            HStack {
                                Image(systemName: "zzz").foregroundStyle(.tint)
                                Text("Snooze All Alarms").bold()
                            }
                            .font(.title3)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .buttonStyle(.bordered)
                    }.padding(.vertical)
                }
            ).listRowBackground(PrecisionSettingsRow())

            Section(
                header: Text("Manage iOS Preferences").foregroundStyle(BlackGoldChrome.mutedText),
                content: {
                    notificationsEnabledStatus

                    manageNotifications
                }
            ).listRowBackground(PrecisionSettingsRow())

            Section(
                header: Text("Notification Center").foregroundStyle(BlackGoldChrome.mutedText),
                content: {
                    PrecisionMenuLabel(title: Text("Glucose Alarms"), screen: .glucoseAlerts)
                        .navigationLink(to: .glucoseAlerts, from: self)

                    PrecisionMenuLabel(title: Text("Device Alarms"), screen: .deviceAlarms)
                        .navigationLink(to: .deviceAlarms, from: self)

                    PrecisionMenuLabel(title: Text("Day & Night Windows"), screen: .alarmWindows)
                        .navigationLink(to: .alarmWindows, from: self)
                }
            ).listRowBackground(PrecisionSettingsRow())

            Section(
                header: Text("Other Notifications").foregroundStyle(BlackGoldChrome.mutedText),
                content: {
                    if #available(iOS 16.2, *) {
                        PrecisionMenuLabel(title: Text("Live Activity"), screen: .liveActivitySettings).navigationLink(to: .liveActivitySettings, from: self)
                    }

                    PrecisionMenuLabel(title: Text("Calendar Events"), screen: .calendarEventSettings).navigationLink(to: .calendarEventSettings, from: self)
                }
            ).listRowBackground(PrecisionSettingsRow())
        }
        .listSectionSpacing(sectionSpacing)
        .onReceive(
            resolver.resolve(AlertPermissionsChecker.self)!.$notificationsDisabled,
            perform: {
                if notificationsDisabled != $0 {
                    notificationsDisabled = $0
                    if notificationsDisabled {
                        showAlert = true
                    }
                }
            }
        )
        .alert(
            isPresented: self.$showAlert,
            content: { self.notificationReminder() }
        )
        .sheet(isPresented: $shouldDisplayHint) {
            SettingInputHintView(
                hintDetent: $hintDetent,
                shouldDisplayHint: $shouldDisplayHint,
                hintLabel: hintLabel ?? "",
                hintText: selectedVerboseHint ?? AnyView(EmptyView()),
                sheetTitle: String(localized: "Help", comment: "Help sheet title")
            )
        }
        .sheet(isPresented: $showSnoozeSheet) {
            SnoozeAlertsSheetView(resolver: resolver, isPresented: $showSnoozeSheet)
        }
        .foregroundStyle(BlackGoldChrome.text, BlackGoldChrome.mutedText)
        .scrollContentBackground(.hidden)
        .background {
            if colorScheme == .dark {
                PrecisionSettingsBackdrop()
            } else {
                appState.trioBackgroundColor(for: colorScheme)
            }
        }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.automatic)
    }
}

extension NotificationsView {
    func notificationReminder() -> Alert {
        Alert(
            title: Text("\u{2757} Notifications are Required"),
            message: Text(
                "Please authorize notifications by tapping 'Open iOS Settings' > 'Notifications' and enable 'Allow Notifications' for 'Notification Center' and 'Banners' Alerts."
            ),
            dismissButton: .default(Text("Ok"))
        )
    }

    @ViewBuilder private func onOff(_ val: Bool) -> some View {
        if val {
            Text(String(localized: "On", comment: "Notification Setting Status is On"))
        } else {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.critical)
                Text(String(localized: "Off", comment: "Notification Setting Status is Off"))
            }
        }
    }

    private var manageNotifications: some View {
        Button(action: { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }) {
            HStack {
                Text(String(localized: "Open iOS Settings", comment: "Manage Permissions in Settings button text"))
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.gray).font(.footnote)
            }
        }
        .accentColor(.primary)
    }

    private var notificationsEnabledStatus: some View {
        HStack {
            Text(String(localized: "Notifications", comment: "Notifications Status text"))
            Spacer()
            onOff(!notificationsDisabled)
        }
    }
}
