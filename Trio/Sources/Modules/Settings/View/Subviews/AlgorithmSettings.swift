//
//  FeatureSettingsView.swift
//  Trio
//
//  Created by Deniz Cengiz on 26.07.24.
//
import Foundation
import SwiftUI
import Swinject

struct AlgorithmSettings: BaseView {
    let resolver: Resolver

    @ObservedObject var state: Settings.StateModel

    @Environment(\.colorScheme) var colorScheme
    @Environment(AppState.self) var appState

    var body: some View {
        Form {
            Section(
                header: Text("Oref Algorithm").foregroundStyle(BlackGoldChrome.mutedText),
                content: {
                    PrecisionMenuLabel(title: Text("Autosens"), screen: .autosensSettings).navigationLink(to: .autosensSettings, from: self)
                    PrecisionMenuLabel(title: Text("Super Micro Bolus (SMB)"), screen: .smbSettings).navigationLink(to: .smbSettings, from: self)
                    PrecisionMenuLabel(title: Text("Dynamic Settings"), screen: .dynamicISF).navigationLink(to: .dynamicISF, from: self)
                    PrecisionMenuLabel(title: Text("Target Behavior"), screen: .targetBehavior).navigationLink(to: .targetBehavior, from: self)
                    PrecisionMenuLabel(title: Text("Additionals"), screen: .algorithmAdvancedSettings).navigationLink(to: .algorithmAdvancedSettings, from: self)
                }
            ).listRowBackground(PrecisionSettingsRow())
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
        .navigationTitle("Algorithm Settings")
        .navigationBarTitleDisplayMode(.automatic)
    }
}
