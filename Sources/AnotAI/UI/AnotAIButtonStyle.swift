import SwiftUI

struct AnotAIButtonStyle: ButtonStyle {
    enum Appearance {
        case standard, plain, primary, link
    }

    let appearance: Appearance

    @Environment(\.controlSize) private var controlSize
    @Environment(\.uiScale) private var uiScale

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
                .font(UIScale.font(size: 13, weight: .semibold, scale: uiScale))
                .foregroundStyle(CoastalTheme.btnInkFg)
                .padding(.horizontal, UIScale.dimension(14, scale: uiScale, min: 11, max: 24))
                .padding(.vertical, UIScale.dimension(8, scale: uiScale, min: 6, max: 14))
                .background(CoastalTheme.btnInkBg, in: RoundedRectangle(cornerRadius: 8))
        case .standard:
            configuration.label
                .font(font)
                .foregroundStyle(configuration.role == .destructive ? CoastalTheme.danger : CoastalTheme.text)
                .padding(.horizontal, UIScale.dimension(9, scale: uiScale, min: 7, max: 16))
                .padding(.vertical, UIScale.dimension(controlSize == .mini || controlSize == .small ? 3 : 5, scale: uiScale, min: 2, max: 10))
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
        case .mini: UIScale.font(.caption2, scale: uiScale)
        case .small: UIScale.font(.caption, scale: uiScale)
        default: UIScale.font(.callout, scale: uiScale)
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
