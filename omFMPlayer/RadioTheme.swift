import SwiftUI
import UIKit

/// System typography stays native and respects the user's preferred text size.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "Как на iPhone"
        case .light: return "Светлая"
        case .dark: return "Графитовая"
        }
    }
    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct RadioPalette {
    let isDark: Bool
    init(_ scheme: ColorScheme) { isDark = scheme == .dark }
    var backgroundTop: Color { Color(hex: isDark ? 0x333B43 : 0xF2F5F6) }
    var backgroundBottom: Color { Color(hex: isDark ? 0x22272D : 0xDDE6E8) }
    var surfaceTop: Color { Color(hex: isDark ? 0x333A42 : 0xF1F5F6) }
    var surfaceBottom: Color { Color(hex: isDark ? 0x292F36 : 0xE2EAEC) }
    var inset: Color { Color(hex: isDark ? 0x242B32 : 0xD9E3E6) }
    var text: Color { Color(hex: isDark ? 0xF4F6F7 : 0x202F38) }
    var secondary: Color { Color(hex: isDark ? 0xB8C3CD : 0x526670) }
    var edge: Color { Color.white.opacity(isDark ? 0.09 : 0.8) }
    var highlight: Color { Color(hex: isDark ? 0x607080 : 0xFFFFFF).opacity(isDark ? 0.17 : 0.85) }
    var shadow: Color { Color(hex: isDark ? 0x10151B : 0x8CA2AE).opacity(isDark ? 0.55 : 0.27) }
    var accent: Color { Color(hex: 0xFF713E) }
    /// Darker orange preserves contrast for small text on the light surface.
    var accentText: Color { Color(hex: isDark ? 0xFF986F : 0xAC3B12) }
    var background: LinearGradient {
        LinearGradient(colors: [backgroundTop, backgroundBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var surface: LinearGradient {
        LinearGradient(colors: [surfaceTop, surfaceBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}

struct RadioBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { RadioPalette(scheme).background.ignoresSafeArea() }
}

struct SoftSurface: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    var radius: CGFloat = 20
    var inset = false

    func body(content: Content) -> some View {
        let palette = RadioPalette(scheme)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                if inset {
                    shape.fill(palette.inset
                        .shadow(.inner(color: palette.shadow.opacity(0.6), radius: 4, x: 2, y: 2))
                        .shadow(.inner(color: palette.highlight.opacity(0.5), radius: 3, x: -2, y: -2)))
                } else {
                    shape.fill(palette.surface)
                        .shadow(color: palette.shadow, radius: 10, x: 5, y: 7)
                        .shadow(color: palette.highlight, radius: 8, x: -4, y: -4)
                }
            }
            .overlay {
                shape.strokeBorder(
                    contrast == .increased ? palette.secondary.opacity(0.7) : palette.edge,
                    lineWidth: contrast == .increased ? 1.5 : 0.75
                )
            }
    }
}

extension View {
    func softSurface(radius: CGFloat = 20, inset: Bool = false) -> some View {
        modifier(SoftSurface(radius: radius, inset: inset))
    }
}

struct SoftButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var radius: CGFloat = 28
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .softSurface(radius: radius, inset: configuration.isPressed)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct OrangeButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        let palette = RadioPalette(scheme)
        configuration.label
            .foregroundStyle(Color.white)
            .background {
                Circle()
                    .fill(LinearGradient(
                        colors: [Color(red: 1, green: 0.54, blue: 0.29), Color(red: 0.95, green: 0.31, blue: 0.12)],
                        startPoint: configuration.isPressed ? .bottomTrailing : .topLeading,
                        endPoint: configuration.isPressed ? .topLeading : .bottomTrailing
                    ))
                    .overlay { Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1) }
                    .shadow(color: palette.shadow, radius: configuration.isPressed ? 3 : 10, x: 0, y: configuration.isPressed ? 2 : 7)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

enum RadioFeedback {
    @MainActor static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
    @MainActor static func playback() { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.65) }
}
