// Adapted from Codenotch, Copyright (c) 2026 Vinz, MIT License.
// See ThirdPartyNotices.txt.
import AppKit
import SwiftUI

/// How Gaugedock is painted, and the ink that reads on it.
enum DockTheme: String, CaseIterable, Identifiable {
    case dark, dock, black, white

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dark: return String(localized: "Dark", bundle: .language)
        case .dock: return String(localized: "Match the Dock", bundle: .language)
        case .black: return String(localized: "Flat Black", bundle: .language)
        case .white: return String(localized: "Flat White", bundle: .language)
        }
    }

    /// Text and marks: white on every look but the white one.
    var ink: Color { self == .white ? .black : .white }
    var nsInk: NSColor { self == .white ? .black : .white }

    /// What it is doing, while it works: Claude's orange where it stands out,
    /// the plain ink where orange would sink into the glass or the white.
    var working: Color {
        switch self {
        case .dark, .black: return ClaudeSpinner.orange
        case .dock: return .white
        case .white: return .black
        }
    }

    /// The pill's fill.
    @ViewBuilder
    func fill<S: Shape>(_ shape: S) -> some View {
        switch self {
        case .dark:
            shape.fill(LinearGradient(colors: [Color.black.opacity(0.92), Color.black.opacity(0.55)],
                                      startPoint: .leading, endPoint: .trailing))
        case .dock:
            // 0.22 read closest to the real Dock, but the Dock carries no text and the pill does:
            // over a white window the glass came out nearly white and the white ink on it all but
            // vanished. 0.60 keeps it dark glass over a light desktop.
            shape.fill(Color.black.opacity(0.60))
        case .black:
            shape.fill(Color.black)
        case .white:
            shape.fill(Color.white)
        }
    }

    /// Glass behind the fill — only the looks that are glass.
    var isGlass: Bool { self == .dark || self == .dock }

    var edge: Color {
        switch self {
        case .dark, .black: return .white.opacity(0.12)
        case .dock: return .white.opacity(0.22)
        case .white: return .black.opacity(0.1)
        }
    }
}

private struct DockThemeKey: EnvironmentKey {
    static let defaultValue = DockTheme.dark
}

extension EnvironmentValues {
    /// The look chosen in Settings, handed down from the pill's root.
    var dockTheme: DockTheme {
        get { self[DockThemeKey.self] }
        set { self[DockThemeKey.self] = newValue }
    }
}
