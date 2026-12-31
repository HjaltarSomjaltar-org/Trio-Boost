import Foundation
import SwiftUI
import Swinject

struct TreatmentsSettingsView: BaseView {
    let resolver: Resolver

    @ObservedObject var state: Settings.StateModel

    @Environment(\.colorScheme) var colorScheme
    @Environment(AppState.self) var appState

    var body: some View {
        Form {
            Section {
                PrecisionMenuLabel(title: Text("Bolus Calculator"), screen: .bolusCalculatorConfig).navigationLink(to: .bolusCalculatorConfig, from: self)
                PrecisionMenuLabel(title: Text("Quick-Pick Treatments"), screen: .quickPickTreatmentsConfig).navigationLink(to: .quickPickTreatmentsConfig, from: self)
                PrecisionMenuLabel(title: Text("Meal Settings"), screen: .mealSettings).navigationLink(to: .mealSettings, from: self)
            }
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
        .navigationTitle("Treatments")
        .navigationBarTitleDisplayMode(.automatic)
    }
}
