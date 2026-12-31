import SwiftUI

/// The same brushed black titanium surface used across the BGTP startup flow.
struct BGTPStartupBackground: View {
    var body: some View {
        ZStack {
            Color.black
            LinearGradient(colors: [Color.black, BlackGoldChrome.charcoal, Color.black],
                           startPoint: .top, endPoint: .bottom)
            PrecisionBrushedMetal()
                .opacity(0.65)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

extension Main {
    struct LoadingView: View {
        @Binding var showError: Bool
        let retry: () -> Void

        private let versionNumber = Bundle.main.releaseVersionNumber ?? String(localized: "Unknown")

        var body: some View {
            ZStack {
                BGTPStartupBackground()

                VStack {
                    Spacer().frame(maxHeight: 92)

                    Image("bgtpLaunchLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 92, height: 92)
                        .shadow(color: Color.white.opacity(0.1), radius: 5, x: 0, y: 0)

                    Text("Trio Boost v\(versionNumber)")
                        .fontWeight(.heavy)
                        .foregroundStyle(BlackGoldChrome.metal(in: .dark))
                        .padding(.vertical)

                    if showError {
                        Spacer().frame(maxHeight: 60)

                        VStack(alignment: .leading, spacing: 12) {
                            Text("Oops, there was an issue!").font(.title3).bold()

                            Text("Something went wrong while loading your data. Please try again in a few moments.")
                                .foregroundStyle(BlackGoldChrome.text)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(BlackGoldChrome.text)
                        .background { BlackGoldInstrumentPlate(quiet: false, radius: 16, primaryFrame: true) }
                        .padding(.horizontal, 24)

                        Spacer()

                        RetryButton(action: retry).padding(.bottom, 60)
                    } else {
                        Spacer().frame(maxHeight: 100)

                        CustomProgressView(text: String(localized: "Getting everything ready for you...")).foregroundStyle(BlackGoldChrome.text)

                        Spacer()
                    }
                }
            }
            .environment(\.colorScheme, .dark)
        }
    }

    struct RetryButton: View {
        var action: () -> Void

        var body: some View {
            Button(action: action) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                    Text("Retry")
                }
                .containerRelativeFrame(.horizontal) { width, _ in width - 60 }
                .frame(height: 50)
                .font(.title3).bold()
                .background { BlackGoldInstrumentPlate(quiet: false, radius: 12) }
                .foregroundStyle(BlackGoldChrome.text)
                .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
            }
        }
    }
}

struct LoadingView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            Main.LoadingView(showError: .constant(false), retry: {})
                .previewDisplayName("Loading")
            Main.LoadingView(showError: .constant(true), retry: {})
                .previewDisplayName("Error")
        }
    }
}
