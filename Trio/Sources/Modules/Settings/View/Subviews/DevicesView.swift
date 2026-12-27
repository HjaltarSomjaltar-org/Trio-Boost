//
//  FeatureSettingsView.swift
//  Trio
//
//  Created by Deniz Cengiz on 26.07.24.
//
import Foundation
import SwiftUI
import Swinject

struct DevicesView: BaseView {
    let resolver: Resolver

    @ObservedObject var state: Settings.StateModel

    @Environment(\.colorScheme) var colorScheme
    @Environment(AppState.self) var appState

    var body: some View {
        Form {
            Section(
                header: Text("Setup & Configuration").foregroundStyle(BlackGoldChrome.mutedText),
                content: {
                    PrecisionMenuLabel(title: Text("Insulin Pump"), screen: .pumpConfig).navigationLink(to: .pumpConfig, from: self)
                    PrecisionMenuLabel(title: Text("Continuous Glucose Monitor"), screen: .cgm).navigationLink(to: .cgm, from: self)
                    PrecisionMenuLabel(title: Text("Smart Watch"), screen: .watch).navigationLink(to: .watch, from: self)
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
        .navigationTitle("Devices")
        .navigationBarTitleDisplayMode(.automatic)
    }
}
