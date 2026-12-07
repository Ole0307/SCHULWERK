import SwiftUI
import AppKit

// MARK: - Farben

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        var number: UInt64 = 0
        Scanner(string: value).scanHexInt64(&number)
        let red, green, blue, alpha: Double
        switch value.count {
        case 8:
            red = Double((number >> 24) & 0xFF) / 255
            green = Double((number >> 16) & 0xFF) / 255
            blue = Double((number >> 8) & 0xFF) / 255
            alpha = Double(number & 0xFF) / 255
        case 6:
            red = Double((number >> 16) & 0xFF) / 255
            green = Double((number >> 8) & 0xFF) / 255
            blue = Double(number & 0xFF) / 255
            alpha = 1
        default:
            red = 0.5; green = 0.5; blue = 0.5; alpha = 1
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            return match == .darkAqua ? dark : light
        })
    }

    static let swCanvas = Color.adaptive(
        light: NSColor(srgbRed: 0.953, green: 0.957, blue: 0.969, alpha: 1),
        dark: NSColor(srgbRed: 0.055, green: 0.059, blue: 0.071, alpha: 1)
    )

    static let swSurface = Color.adaptive(
        light: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
        dark: NSColor(srgbRed: 0.086, green: 0.094, blue: 0.110, alpha: 1)
    )

    static let swSurfaceAlt = Color.adaptive(
        light: NSColor(srgbRed: 0.976, green: 0.980, blue: 0.988, alpha: 1),
        dark: NSColor(srgbRed: 0.110, green: 0.118, blue: 0.137, alpha: 1)
    )

    static let swStroke = Color.adaptive(
        light: NSColor.black.withAlphaComponent(0.075),
        dark: NSColor.white.withAlphaComponent(0.085)
    )

    static let swInset = Color.adaptive(
        light: NSColor.black.withAlphaComponent(0.035),
        dark: NSColor.white.withAlphaComponent(0.045)
    )

    static let swTextSecondary = Color(nsColor: .secondaryLabelColor)
    static let swTextTertiary = Color(nsColor: .tertiaryLabelColor)
}

enum GradeColor {
    static func color(for value: Double) -> Color {
        switch value {
        case ..<1.6: return .green
        case 1.6..<2.6: return .teal
        case 2.6..<3.6: return .blue
        case 3.6..<4.01: return .orange
        default: return .red
        }
    }

    static func color(forPercent percent: Double) -> Color {
        color(for: GradingEngine.germanGrade(fromPercent: percent))
    }
}

// MARK: - Typografie

enum SWFont {
    static let display = Font.system(size: 30, weight: .bold, design: .default)
    static let pageTitle = Font.system(size: 25, weight: .bold)
    static let sectionTitle = Font.system(size: 15, weight: .semibold)
    static let cardTitle = Font.system(size: 13, weight: .semibold)
    static let body = Font.system(size: 13)
    static let bodyStrong = Font.system(size: 13, weight: .semibold)
    static let secondary = Font.system(size: 12)
    static let caption = Font.system(size: 11)
    static let tiny = Font.system(size: 10, weight: .medium)
    static let bigNumber = Font.system(size: 30, weight: .semibold, design: .rounded)
    static let number = Font.system(size: 15, weight: .semibold, design: .rounded)
    static let mono = Font.system(size: 12, design: .monospaced)
    static let monoSmall = Font.system(size: 11, design: .monospaced)
}

// MARK: - Abstände & Radien

enum SWSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 6
    static let sm: CGFloat = 10
    static let md: CGFloat = 14
    static let lg: CGFloat = 20
    static let xl: CGFloat = 28
    static let xxl: CGFloat = 40
}

enum SWRadius {
    static let xs: CGFloat = 6
    static let sm: CGFloat = 8
    static let md: CGFloat = 10
    static let lg: CGFloat = 14
    static let xl: CGFloat = 18
    static let pill: CGFloat = 999
}

// MARK: - Akzent & Erscheinungsbild

extension SchoolStore {
    var accentColor: Color {
        if let hex = data.settings.accent.hex { return Color(hex: hex) }
        return Color(nsColor: .controlAccentColor)
    }

    var preferredScheme: ColorScheme? {
        switch data.settings.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    func subjectColor(_ subjectID: UUID?) -> Color {
        Color(hex: subjectColorHex(subjectID))
    }

    var gradeSystem: GradeSystem { data.settings.gradeSystem }
}

private struct SWGlassEnabledKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var swUsesGlass: Bool {
        get { self[SWGlassEnabledKey.self] }
        set { self[SWGlassEnabledKey.self] = newValue }
    }
}

extension View {
    /// Dezente Kartenoberfläche mit Rand und weichem Schatten.
    func swCard(cornerRadius: CGFloat = SWRadius.lg, padding: CGFloat? = SWSpacing.lg) -> some View {
        self
            .padding(padding ?? 0)
            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.swStroke, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 4)
    }

    /// Liquid Glass auf macOS 26, sonst ein Material-Fallback. Die
    /// Einstellung „Liquid Glass“ kann das Material abschalten.
    func swGlass(cornerRadius: CGFloat = SWRadius.xl) -> some View {
        modifier(SWGlassModifier(cornerRadius: cornerRadius))
    }

    func swHoverScale(_ enabled: Bool = true) -> some View {
        modifier(HoverScaleModifier(enabled: enabled))
    }
}

private struct SWGlassModifier: ViewModifier {
    var cornerRadius: CGFloat
    @Environment(\.swUsesGlass) private var usesGlass

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *), usesGlass {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.swStroke, lineWidth: 1))
        }
    }
}

private struct HoverScaleModifier: ViewModifier {
    var enabled: Bool
    @State private var hovered = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(hovered && enabled ? 1.012 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: hovered)
            .onHover { hovered = $0 }
    }
}
