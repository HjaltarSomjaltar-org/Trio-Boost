import SwiftUI

/// Only reusable appearance preferences, independent of all therapy settings.
struct LiquidFireV15AppearanceView: View {
    @AppStorage("fireReflections") private var reflections = LiquidFireConfiguration.reflectionsEnabled
    @AppStorage("fireIntensity") private var intensity = LiquidFireConfiguration.intensity
    @AppStorage("ambientFireIntensity") private var ambient = LiquidFireConfiguration.ambientIntensity
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        List {
            Section {
                Toggle("Metallic reflections", isOn: $reflections)
                slider("Brushed metal texture", value: $intensity)
                slider("Background texture", value: $ambient)
                Button("Reset appearance to defaults") {
                    reflections = LiquidFireConfiguration.reflectionsEnabled
                    intensity = LiquidFireConfiguration.intensity
                    ambient = LiquidFireConfiguration.ambientIntensity
                }
            } header: {
                Text("Visual preferences")
            } footer: {
                Text("Titanium Precision uses static, opaque metal surfaces in Dark Mode, including with reduced transparency and increased contrast. Increased contrast keeps the bevels and quiets the face reflections. These options do not control therapy.")
            }
            .listRowBackground(LiquidFireV15MenuBackground())
        }
        .scrollContentBackground(.hidden)
        .background(LiquidFireV15ScreenBackground(fallback: Color(.systemGroupedBackground)))
        .navigationTitle("Titanium Precision")
    }

    private func slider(_ label: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                Spacer()
                Text(value.wrappedValue, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: 0...1)
                .tint(colorScheme == .dark ? .orange : .accentColor)
                .accessibilityLabel(label)
        }
    }
}
