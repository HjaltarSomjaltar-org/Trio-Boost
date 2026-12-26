import SwiftUI

/// The only persistent values here are V15 appearance preferences.
struct LiquidFireV15AppearanceView: View {
    @AppStorage("fireAnimations") private var animations = LiquidFireConfiguration.animationsEnabled
    @AppStorage("fireReflections") private var reflections = LiquidFireConfiguration.reflectionsEnabled
    @AppStorage("fireIntensity") private var intensity = LiquidFireConfiguration.intensity
    @AppStorage("fireSpeed") private var speed = LiquidFireConfiguration.speed
    @AppStorage("ambientFireIntensity") private var ambient = LiquidFireConfiguration.ambientIntensity
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        List {
            Section {
                Toggle("Animations", isOn: $animations)
                Toggle("Reflections", isOn: $reflections)
                slider("Fire intensity", value: $intensity)
                slider("Ambient intensity", value: $ambient)
                slider("Animation speed", value: $speed)
                    .disabled(!animations)
                Button("Reset appearance to defaults") {
                    animations = LiquidFireConfiguration.animationsEnabled
                    reflections = LiquidFireConfiguration.reflectionsEnabled
                    intensity = LiquidFireConfiguration.intensity
                    speed = LiquidFireConfiguration.speed
                    ambient = LiquidFireConfiguration.ambientIntensity
                }
            } header: {
                Text("Visual preferences")
            } footer: {
                Text("Obsidian Nova applies in Dark Mode. Reduced transparency and increased contrast retain solid obsidian surfaces and static molten edges. Reduce Motion also pauses animation. These options do not control therapy.")
            }
            .listRowBackground(LiquidFireV15MenuBackground())
        }
        .scrollContentBackground(.hidden)
        .background(LiquidFireV15ScreenBackground(fallback: Color(.systemGroupedBackground)))
        .navigationTitle("Obsidian Nova")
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
