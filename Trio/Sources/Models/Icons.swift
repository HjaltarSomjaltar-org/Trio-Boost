import SwiftUI
import UIKit

enum Icon_: String, CaseIterable, Identifiable {
    case bgtpBoost
    case bgtpPlatinum
    case bgtpTitaniumIce
    case bgtpSilverChampagne
    case trioBlack
    case liqglass
    case trioWhiteShadow
    case trioColorBG
    case trioWhite
    case trioCircledNoBackground
    case trio3D
    case wilford = "diabeetus"
    case catWithPod
    case catWithPodWhite = "catWithPodWhiteBG"
    var id: String { rawValue }

    var image: Image { Image("app_icon_images/\(rawValue)") }

    static func matching(_ theme: BGTPMetalTheme) -> Self {
        switch theme {
        case .blackGold: return .bgtpBoost
        case .platinumGraphite: return .bgtpPlatinum
        case .titaniumIce: return .bgtpTitaniumIce
        case .silverChampagne: return .bgtpSilverChampagne
        }
    }

    var metalTheme: BGTPMetalTheme? {
        BGTPMetalTheme.allCases.first { Self.matching($0) == self }
    }

    /// The icon chosen at build time with APP_ICON (CFBundlePrimaryIcon). The system shows it when no alternate icon
    /// is set, so it can be any of the icons, not only trioBlack.
    static let primary: Icon_ = {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let name = (icons?["CFBundlePrimaryIcon"] as? [String: Any])?["CFBundleIconName"] as? String
        return name.flatMap(Icon_.init(rawValue:)) ?? .bgtpBoost
    }()
}

@MainActor final class Icons: ObservableObject {
    @Published private(set) var appIcon: Icon_
    @Published private(set) var isChangingAppIcon = false

    init() {
        appIcon = UIApplication.shared.alternateIconName.flatMap(Icon_.init(rawValue:)) ?? .primary
    }

    func setAlternateAppIcon(icon: Icon_) {
        guard !isChangingAppIcon else { return }
        // Selecting a BGTP icon and selecting a BGTP finish are the same preference.
        if let finish = icon.metalTheme, BGTPThemeStore.shared.selected != finish {
            BGTPThemeStore.shared.selected = finish
        }
        guard icon != appIcon, UIApplication.shared.supportsAlternateIcons else { return }
        isChangingAppIcon = true
        Task {
            defer { isChangingAppIcon = false }
            do {
                try await UIApplication.shared.setAlternateIconName(icon == .primary ? nil : icon.rawValue)
                appIcon = icon
            } catch {
                warning(.ui, "Changing the app icon failed", error: error)
            }
        }
    }
}
