import SwiftUI

struct AnotAIButtonStyle: ButtonStyle {
    enum Appearance {
        case standard, plain, primary, link
    }

    let appearance: Appearance

    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        label(configuration)
            .contentShape(Rectangle())
            .modifier(ButtonFeedback(isPressed: configuration.isPressed))
    }

    @ViewBuilder
    private func label(_ configuration: Configuration) -> some View {
        switch appearance {
        case .plain:
            configuration.label
        case .link:
            configuration.label.foregroundStyle(CoastalTheme.accent)
        case .primary:
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(CoastalTheme.btnInkFg)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(CoastalTheme.btnInkBg, in: RoundedRectangle(cornerRadius: 8))
        case .standard:
            configuration.label
                .font(font)
                .foregroundStyle(configuration.role == .destructive ? CoastalTheme.danger : CoastalTheme.text)
                .padding(.horizontal, 9)
                .padding(.vertical, controlSize == .mini || controlSize == .small ? 3 : 5)
                .background(CoastalTheme.surface, in: RoundedRectangle(cornerRadius: 6))
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(CoastalTheme.border)
                        .allowsHitTesting(false)
                }
        }
    }

    private var font: Font {
        switch controlSize {
        case .mini: .caption2
        case .small: .caption
        default: .callout
        }
    }
}

extension ButtonStyle where Self == AnotAIButtonStyle {
    static var anotaiStandard: Self { .init(appearance: .standard) }
    static var anotaiPlain: Self { .init(appearance: .plain) }
    static var anotaiPrimary: Self { .init(appearance: .primary) }
    static var anotaiLink: Self { .init(appearance: .link) }
}

private struct ButtonFeedback: ViewModifier {
    let isPressed: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    private var opacity: Double {
        if !isEnabled { return 0.45 }
        if isPressed { return 0.80 }
        return isHovered ? 0.92 : 1
    }

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .scaleEffect(isEnabled && isPressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: isPressed ? 0.09 : 0.17), value: isPressed)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: isHovered)
            .onHover { isHovered = $0 }
    }
}
