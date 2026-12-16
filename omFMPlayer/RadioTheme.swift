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
    var backgroundTop: Color { Color(hex: isDark ? 0x343C45 : 0xE8EEF1) }
    var backgroundBottom: Color { Color(hex: isDark ? 0x2C333B : 0xDDE6EA) }
    var surfaceTop: Color { Color(hex: isDark ? 0x3E4853 : 0xF4F8FA) }
    var surfaceBottom: Color { Color(hex: isDark ? 0x29313A : 0xCDD9E0) }
    var inset: Color { Color(hex: isDark ? 0x283039 : 0xD3DFE5) }
    var text: Color { Color(hex: isDark ? 0xF4F6F7 : 0x202F38) }
    var secondary: Color { Color(hex: isDark ? 0xC1CBD4 : 0x485D69) }
    var edge: Color { Color.white.opacity(isDark ? 0.15 : 0.85) }
    var highlight: Color { Color(hex: isDark ? 0x66798D : 0xFFFFFF).opacity(isDark ? 0.38 : 1) }
    var shadow: Color { Color(hex: isDark ? 0x11171D : 0x8198A8).opacity(isDark ? 0.85 : 0.48) }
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
                        .shadow(.inner(color: palette.shadow, radius: 7, x: 5, y: 5))
                        .shadow(.inner(color: palette.highlight, radius: 5, x: -4, y: -4)))
                } else {
                    shape.fill(palette.surface
                        .shadow(.inner(color: Color.white.opacity(palette.isDark ? 0.07 : 0.5), radius: 2, x: 1, y: 1))
                        .shadow(.inner(color: palette.shadow.opacity(0.22), radius: 2, x: -1, y: -1)))
                        .shadow(color: palette.shadow, radius: 9, x: 8, y: 9)
                        .shadow(color: palette.highlight, radius: 8, x: -6, y: -6)
                }
            }
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(palette.secondary.opacity(0.7), lineWidth: 1.5)
                } else {
                    shape.strokeBorder(LinearGradient(
                        colors: inset ? [Color.clear, palette.edge.opacity(0.7)] : [palette.edge, Color.clear, palette.shadow.opacity(0.2)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ), lineWidth: 0.8)
                }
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
                    .fill(palette.inset
                        .shadow(.inner(color: palette.shadow, radius: 5, x: 3, y: 3))
                        .shadow(.inner(color: palette.highlight, radius: 4, x: -3, y: -3)))
                    .padding(-7)
                Circle()
                    .fill(LinearGradient(
                        colors: [Color(red: 1, green: 0.49, blue: 0.24), Color(red: 0.86, green: 0.25, blue: 0.08)],
                        startPoint: configuration.isPressed ? .bottomTrailing : .topLeading,
                        endPoint: configuration.isPressed ? .topLeading : .bottomTrailing
                    ))
                    .overlay { Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1) }
                    .shadow(color: palette.shadow, radius: configuration.isPressed ? 2 : 6, x: 3, y: configuration.isPressed ? 1 : 5)
                    .padding(configuration.isPressed ? 2 : 0)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

enum RadioFeedback {
    @MainActor static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
    @MainActor static func playback() { UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.65) }
}
