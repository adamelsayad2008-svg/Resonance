import SwiftUI

enum AccentChoice: String, CaseIterable, Identifiable {
    case pink, red, orange, green, teal, blue, purple

    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    var color: Color {
        switch self {
        case .pink: return Color(red: 1.00, green: 0.27, blue: 0.47)
        case .red: return Color(red: 1.00, green: 0.23, blue: 0.19)
        case .orange: return Color(red: 1.00, green: 0.58, blue: 0.00)
        case .green: return Color(red: 0.20, green: 0.78, blue: 0.35)
        case .teal: return Color(red: 0.19, green: 0.69, blue: 0.78)
        case .blue: return Color(red: 0.04, green: 0.52, blue: 1.00)
        case .purple: return Color(red: 0.69, green: 0.32, blue: 0.87)
        }
    }
}

enum AppearanceChoice: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    @Published var accent: AccentChoice {
        didSet { UserDefaults.standard.set(accent.rawValue, forKey: "accent") }
    }
    @Published var appearance: AppearanceChoice {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "appearance") }
    }

    var color: Color { accent.color }
    var scheme: ColorScheme? { appearance.scheme }

    private init() {
        let a = UserDefaults.standard.string(forKey: "accent") ?? ""
        let p = UserDefaults.standard.string(forKey: "appearance") ?? ""
        accent = AccentChoice(rawValue: a) ?? .pink
        appearance = AppearanceChoice(rawValue: p) ?? .system
    }
}
