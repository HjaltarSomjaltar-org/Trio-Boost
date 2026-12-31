//
//  FeatureSettingsView.swift
//  Trio
//
//  Created by Deniz Cengiz on 26.07.24.
//
import Foundation
import HealthKit
import SwiftUI
import Swinject

struct ServicesView: BaseView {
    let resolver: Resolver

    @ObservedObject var state: Settings.StateModel

    @Environment(\.colorScheme) var colorScheme
    @Environment(AppState.self) var appState

    var body: some View {
        Form {
            Section(
                header: Text("Connected Services").foregroundStyle(BlackGoldChrome.mutedText),
                content: {
                    PrecisionMenuLabel(title: Text("Nightscout"), screen: .nighscoutConfig).navigationLink(to: .nighscoutConfig, from: self)
                    PrecisionMenuLabel(title: Text("Tidepool"), screen: .tidepoolConfig).navigationLink(to: .tidepoolConfig, from: self)
                    if HKHealthStore.isHealthDataAvailable() {
                        PrecisionMenuLabel(title: Text("Apple Health"), screen: .healthkit).navigationLink(to: .healthkit, from: self)
                    }
                }
            )
            .listRowBackground(PrecisionSettingsRow())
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
        .navigationTitle("Services")
        .navigationBarTitleDisplayMode(.automatic)
    }
}
