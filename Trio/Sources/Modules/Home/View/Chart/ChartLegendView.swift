import SwiftUI

struct ChartLegendView: View {
    @Environment(AppState.self) var appState
    @Environment(\.colorScheme) var colorScheme

    var state: Home.StateModel

    @State var legendSheetDetent = PresentationDetent.large

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading) {
                Text(
                    "The main chart in Trio is made up of various elements and shapes. Find their meanings below."
                )
                .font(.subheadline)
                .foregroundColor(.secondary)
                .padding(.top, 50)

                List {
                    Section {
                        VStack(alignment: .leading) {
                            Text("Chart Gestures").bold().padding(.bottom, 5).textCase(.uppercase)

                            DefinitionRow(
                                term: String(localized: "Drag"),
                                definition: Text(
                                    "Pans the chart through time. Flick and let go to keep it gliding."
                                ),
                                color: Color.primary,
                                iconString: "hand.draw"
                            )

                            DefinitionRow(
                                term: String(localized: "Pinch"),
                                definition: Text(
                                    "Zooms continuously, between one hour and a full day on screen."
                                ),
                                color: Color.primary,
                                iconString: "hand.pinch"
                            )

                            DefinitionRow(
                                term: String(localized: "Double-Tap"),
                                definition: Text(
                                    "Steps through the zoom presets — 6, 12 and 24 hours — keeping the right-hand edge of the window where it is."
                                ),
                                color: Color.primary,
                                iconString: "hand.tap"
                            )

                            DefinitionRow(
                                term: String(localized: "Press and Hold"),
                                definition: VStack(alignment: .leading, spacing: 10) {
                                    Text("Rest a finger on the chart to inspect a single reading with its IOB and COB.")
                                    Text(
                                        "Keep your finger down and slide to scrub along the curve; slide to either edge and the chart pans along with you."
                                    )
                                },
                                color: Color.primary,
                                iconString: "hand.point.up.left"
                            )
                        }.listRowBackground(DarkFireMenuBackground())
                    }

                    Section {
                        VStack(alignment: .leading) {
                            Text("Forecasts").bold().padding(.bottom, 5).textCase(.uppercase)
                            Text(
                                "The oref algorithm determines insulin dosing based on a number of scenarios that it estimates with different types of forecasts."
                            )
                            .font(.subheadline)
                            .foregroundColor(.primary)

                            if state.forecastDisplayType == .lines {
                                legendLinesView
                            } else {
                                legendConeOfUncertaintyView
                            }
                        }.listRowBackground(DarkFireMenuBackground())

                        VStack(alignment: .leading) {
                            Text("Other Elements & Shapes").bold().padding(.bottom, 5).textCase(.uppercase)

                            DefinitionRow(
                                term: String(localized: "Scheduled Basal Rate"),
                                definition: VStack(alignment: .leading, spacing: 10) {
                                    Text("This dotted line represents the hourly insulin rate of your scheduled basal insulin.")
                                    Text(
                                        "To review or change your scheduled basal rates, go to Settings > Therapy > Basal Rates."
                                    )
                                },
                                color: Color.insulin,
                                iconString: "ellipsis"
                            )

                            DefinitionRow(
                                term: String(localized: "Temporary Basal Rate (TBR)"),
                                definition: Text(
                                    "Shows current or past TBRs, which can be set by the oref algorithm or manually."
                                ),
                                color: Color.insulin,
                                iconString: "square"
                            )

                            DefinitionRow(
                                term: String(localized: "Pump Suspension"),
                                definition: Text("Indicates when insulin delivery was paused, i.e. pump is suspended."),
                                color: Color.loopGray.opacity(colorScheme == .dark ? 0.3 : 0.8),
                                iconString: "square.fill"
                            )

                            DefinitionRow(
                                term: String(localized: "CGM Glucose Value"),
                                definition: VStack(alignment: .leading, spacing: 10) {
                                    if state.settingsManager.settings.smoothGlucose {
                                        Text(
                                            "Colored dots represent original CGM glucose readings. The gray line represents glucose smoothed using Adaptive Smoothing (UKF). Smoothed values may differ from actual CGM readings."
                                        )
                                        Text(
                                            "Glucose values use the existing dynamic glucose color palette."
                                        )
                                    } else {
                                        Text(
                                            "Displays real-time glucose readings from your CGM. Glucose values use the existing dynamic glucose color palette."
                                        )
                                    }
                                    Text(
                                        "Titanium Precision uses the same glucose colors across the dashboard and chart."
                                    )
                                    if state.settingsManager.settings.smoothGlucose {
                                        Text(
                                            "To disable smoothing, go to Settings > Devices > Continuous Glucose Monitor > Smooth Glucose Value and toggle off the setting."
                                        )
                                    }
                                },
                                color: Color.green,
                                iconString: "circle.fill"
                            )

                            DefinitionRow(
                                term: String(localized: "Glucose Peaks"),
                                definition: Text("Flame labels identify local glucose maxima and minima when Show Glucose Peaks is enabled."),
                                color: Color.orange,
                                iconString: "flame.fill"
                            )

                            DefinitionRow(
                                term: String(localized: "Smoothed Glucose"),
                                definition: Text("The gray line represents smoothed glucose when smoothing is enabled."),
                                color: Color.secondary,
                                iconString: "line.diagonal"
                            )

                            DefinitionRow(
                                term: String(localized: "Manual Glucose Measurement"),
                                definition: Text("Manually entered blood glucose, such as a fingerstick test."),
                                color: Color.red,
                                iconString: "drop.fill"
                            )

                            DefinitionRow(
                                term: String(localized: "Bolus"),
                                definition: Text("Downward arrow markers represent non-SMB insulin doses delivered by the pump."),
                                color: Color.insulin,
                                iconString: "arrowtriangle.down.fill"
                            )

                            DefinitionRow(
                                term: String(localized: "SMB"),
                                definition: Text("Hexagonal bolt markers represent automated super-micro-boluses. The marker height and dose color retain the same meaning as the original chart."),
                                color: Color.insulin,
                                iconString: "hexagon"
                            )

                            DefinitionRow(
                                term: String(localized: "External Insulin"),
                                definition: Text("Purple diamonds represent insulin administered externally, for example with an insulin pen."),
                                color: Color.purple,
                                iconString: "rhombus.fill"
                            )

                            DefinitionRow(
                                term: String(localized: "Carb Entry"),
                                definition: Text("Tracks the carbohydrates you eat, entered to guide insulin dosing."),
                                color: Color(red: 1, green: 0.761, blue: 0.302),
                                iconString: "arrowtriangle.down.fill",
                                shouldRotateIcon: true
                            )

                            DefinitionRow(
                                term: String(localized: "Fat-Protein Carb Equivalent"),
                                definition: VStack(alignment: .leading, spacing: 10) {
                                    Text(
                                        "Represents carb equivalent for fat and protein, calculated using the Warsaw Method."
                                    )
                                    Text(
                                        "To enable or configure Warsaw Method application in Trio, go to Settings > Features > Meal Settings."
                                    )
                                },
                                color: Color.brown,
                                iconString: "circle.fill"
                            )

                            DefinitionRow(
                                term: String(localized: "Override"),
                                definition: Text(
                                    "Indicates when an override is or was active, temporarily changing therapy settings (e.g., basal rate, insulin sensitivity, carb ratio, target glucose, or whether Trio can dose SMBs)."
                                ),
                                color: Color.purple.opacity(0.4),
                                iconString: "button.horizontal.fill"
                            )

                            DefinitionRow(
                                term: String(localized: "Temporary Target"),
                                definition: Text(
                                    "Marks when a short-term temporary glucose target is or was active, (potentially) altering when or how much insulin is delivered."
                                ),
                                color: Color.green.opacity(0.4),
                                iconString: "button.horizontal.fill"
                            )

                            DefinitionRow(
                                term: String(localized: "Past Insulin-on-Board (IOB)"),
                                definition: Text(
                                    "Shows the IOB value calculated by the algorithm at a specific time in the past. These values are snapshots and won’t change if insulin is added or removed after the fact."
                                ),
                                color: Color(red: 0.122, green: 0.478, blue: 1),
                                iconString: "line.diagonal"
                            )

                            DefinitionRow(
                                term: String(localized: "Projected Insulin-on-Board (IOB)"),
                                definition: Text("Estimated future insulin on board, displayed as a dotted blue line."),
                                color: Color(red: 0.259, green: 0.710, blue: 1),
                                iconString: "ellipsis"
                            )
                        }.listRowBackground(DarkFireMenuBackground())
                    }
                }
                .scrollContentBackground(.hidden)
                .navigationBarTitle("Chart Legend", displayMode: .inline)
                .padding(.trailing, 10)
                .padding(.bottom, 15)

                Button {
                    state.isLegendPresented.toggle()
                } label: {
                    Text("Got it!").bold().frame(maxWidth: .infinity, minHeight: 30, alignment: .center)
                }
                .buttonStyle(.bordered)
                .padding(.top)
            }
            .padding([.horizontal, .bottom])
            .listSectionSpacing(10)
            .ignoresSafeArea(edges: .top)
            .presentationDetents(
                [.fraction(0.9), .large],
                selection: $legendSheetDetent
            )
        }
    }

    var legendLinesView: some View {
        Group {
            DefinitionRow(
                term: String(localized: "IOB (Insulin on Board)"),
                definition: Text(
                    "Forecasts future glucose readings based on the amount of insulin still active in the body."
                ),
                color: Color(red: 0.216, green: 0.812, blue: 1)
            )

            DefinitionRow(
                term: String(localized: "ZT (Zero-Temp)"),
                definition: Text(
                    "Forecasts the worst-case future glucose reading scenario if no carbs are absorbed and insulin delivery is stopped until glucose starts rising."
                ),
                color: Color(red: 0.831, green: 1, blue: 0)
            )

            DefinitionRow(
                term: String(localized: "COB (Carbs on Board)"),
                definition: Text(
                    "Forecasts future glucose reading changes by considering the amount of carbohydrates still being absorbed in the body."
                ),
                color: Color(red: 1, green: 0.761, blue: 0.302)
            )

            DefinitionRow(
                term: String(localized: "UAM (Unannounced Meal)"),
                definition: Text(
                    "Forecasts future glucose levels and insulin dosing needs for unexpected meals or other causes of glucose reading increases without prior notice."
                ),
                color: Color(red: 1, green: 0.2, blue: 0.6)
            )
        }
    }

    var legendConeOfUncertaintyView: some View {
        DefinitionRow(
            term: String(localized: "Cone of Uncertainty"),
            definition: VStack(alignment: .leading, spacing: 10) {
                Text(
                    "For simplicity reasons, oref's various forecast curves are displayed as a \"Cone of Uncertainty\" that depicts a possible, forecasted range of future glucose fluctuation based on the current data and the algorithm's result."
                )
                Text(
                    "To modify how the forecast is displayed, go to Settings > Features > User Interface > Forecast Display Type."
                )
            },
            color: Color.blue.opacity(0.5)
        )
    }
}
