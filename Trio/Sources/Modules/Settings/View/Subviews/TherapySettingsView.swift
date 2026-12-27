//
//  FeatureSettingsView.swift
//  Trio
//
//  Created by Deniz Cengiz on 26.07.24.
//
import Foundation
import SwiftUI
import Swinject

struct TherapySettingsView: BaseView {
    let resolver: Resolver

    @ObservedObject var state: Settings.StateModel

    @Environment(\.colorScheme) var colorScheme
    @Environment(AppState.self) var appState

    var body: some View {
        Form {
            Section(
                header: Text("Basic Settings").foregroundStyle(BlackGoldChrome.mutedText),
                content: {
                    PrecisionMenuLabel(title: Text("Units and Limits"), screen: .unitsAndLimits).navigationLink(to: .unitsAndLimits, from: self)
                }
            )
            .listRowBackground(PrecisionSettingsRow())

            Section(
                header: Text("Profiles").foregroundStyle(BlackGoldChrome.mutedText),
                content: {
                    PrecisionMenuLabel(title: Text("Therapy Profiles"), screen: .therapyProfiles).navigationLink(to: .therapyProfiles, from: self)
                }
            )
            .listRowBackground(PrecisionSettingsRow())

            Section(
                header: Text("Basic Insulin Rates & Targets").foregroundStyle(BlackGoldChrome.mutedText),
                content: {
                    PrecisionMenuLabel(title: Text("Glucose Targets"), screen: .targetsEditor).navigationLink(to: .targetsEditor, from: self)
                    PrecisionMenuLabel(title: Text("Basal Rates"), screen: .basalProfileEditor).navigationLink(to: .basalProfileEditor, from: self)
                    PrecisionMenuLabel(title: Text("Carb Ratios"), screen: .crEditor).navigationLink(to: .crEditor, from: self)
                    PrecisionMenuLabel(title: Text("Insulin Sensitivities"), screen: .isfEditor).navigationLink(to: .isfEditor, from: self)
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
        .navigationTitle("Therapy Settings")
        .navigationBarTitleDisplayMode(.automatic)
    }
}
