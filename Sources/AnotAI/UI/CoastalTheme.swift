import SwiftUI
import AppKit

enum WorkspaceMotion {
    static let assistantReply = Animation.easeOut(duration: 0.3)
    static let assistantReplyTransition = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .offset(y: 8)),
        removal: .opacity
    )
    static let content = Animation.easeInOut(duration: 0.17)
    static let panel = Animation.easeInOut(duration: 0.26)
    static let minutesReveal = Animation.easeOut(duration: 0.30)
    static let minutesTransition = AnyTransition.asymmetric(
        insertion: .offset(y: 8).combined(with: .opacity),
        removal: .opacity
    )
}

/// AnotAI's semantic palette for the light and dark macOS appearances.
enum CoastalTheme {
    private static func dynamic(light: UInt32, dark: UInt32, alpha: Double = 1.0) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
        })
    }

    private static let brandBlue: UInt32 = 0x164194
    static let brand = dynamic(light: brandBlue, dark: brandBlue)

    static let background = dynamic(light: 0xFFFFFF, dark: 0x101010)
    static let workspace = dynamic(light: 0xF2F3F5, dark: 0x101010)
    static let surface = dynamic(light: 0xFFFFFF, dark: 0x171717)
    static let surfaceSoft = dynamic(light: 0xF6F6F6, dark: 0x1E1E1E)
    static let surfaceRaised = dynamic(light: 0xEBEBEB, dark: 0x292929)
    static let text = dynamic(light: 0x000000, dark: 0xFFFFFF)
    static let bodyText = dynamic(light: 0x303030, dark: 0xE0E0E0)
    static let secondaryText = dynamic(light: 0x555555, dark: 0xB5B5B5)
    static let faintText = dynamic(light: 0x686868, dark: 0x9B9B9B)
    static let accent = dynamic(light: brandBlue, dark: 0xABC5FF)
    static let accentSoft = dynamic(light: 0xEEF3FC, dark: 0x1B2A48)
    static let separator = dynamic(light: 0xE4E4E4, dark: 0x333333)
    static let border = dynamic(light: 0xD2D2D2, dark: 0x494949)
    static let selectionBg = accentSoft

    static let danger = dynamic(light: 0xAB3029, dark: 0xFFAAA1)
    static let dangerAction = dynamic(light: 0xAB3029, dark: 0xAB3029)
    static let dangerSoft = dynamic(light: 0xFFF0EE, dark: 0x39201E)
    static let ok = dynamic(light: 0x177347, dark: 0x8DDCB0)
    static let infoBg = accentSoft
    static let infoBorder = dynamic(light: 0xCBD8EF, dark: 0x3D5074)
    static let infoFg = accent
    static let warnBg = dynamic(light: 0xFCF7EA, dark: 0x2C2514)
    static let warnFg = dynamic(light: 0x79601E, dark: 0xE9C46A)
    static let warnBorder = dynamic(light: 0xEDE3C6, dark: 0x4A3D1D)
    static let btnInkBg = dynamic(light: 0x000000, dark: 0xFFFFFF)
    static let btnInkFg = dynamic(light: 0xFFFFFF, dark: 0x000000)
}

extension View {
    func anotaiPanel() -> some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        return self
            .background(CoastalTheme.surface, in: shape)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(CoastalTheme.separator, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }

    func anotaiCard(padding: CGFloat = 14) -> some View {
        self
            .padding(padding)
            .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(CoastalTheme.separator, lineWidth: 1))
    }

    func anotaiTab(isSelected: Bool) -> some View {
        modifier(AnotAITabModifier(isSelected: isSelected))
    }
}

private struct AnotAITabModifier: ViewModifier {
    @Environment(\.uiScale) private var uiScale
    let isSelected: Bool

    func body(content: Content) -> some View {
        content
            .anotaiFont(size: 12.5, weight: isSelected ? .semibold : .medium)
            .foregroundStyle(isSelected ? CoastalTheme.accent : CoastalTheme.secondaryText)
            .padding(.horizontal, UIScale.dimension(10, scale: uiScale, min: 8, max: 18))
            .padding(.vertical, UIScale.dimension(7, scale: uiScale, min: 5, max: 13))
            .background(isSelected ? CoastalTheme.selectionBg : Color.clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
    }
}
