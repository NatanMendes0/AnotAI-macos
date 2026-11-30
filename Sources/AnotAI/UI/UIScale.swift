import SwiftUI

private struct UIScaleKey: EnvironmentKey {
    static let defaultValue: Double = AppZoom.defaultScale
}

extension EnvironmentValues {
    var uiScale: Double {
        get { self[UIScaleKey.self] }
        set { self[UIScaleKey.self] = AppZoom.clamp(newValue) }
    }
}

enum AnotAITextStyle {
    case largeTitle
    case title2
    case title3
    case headline
    case body
    case callout
    case caption
    case caption2

    var baseSize: CGFloat {
        switch self {
        case .largeTitle: return 26
        case .title2: return 17
        case .title3: return 15
        case .headline: return 13
        case .body: return 13
        case .callout: return 12
        case .caption: return 11
        case .caption2: return 10
        }
    }

    var defaultWeight: Font.Weight {
        switch self {
        case .headline: return .semibold
        default: return .regular
        }
    }
}

enum UIScale {
    static func size(_ base: CGFloat, scale: Double) -> CGFloat {
        let clamped = AppZoom.clamp(scale)
        let scaled = base * CGFloat(clamped)
        return max(1, (scaled * 2).rounded() / 2)
    }

    static func dimension(
        _ base: CGFloat,
        scale: Double,
        min minVal: CGFloat? = nil,
        max maxVal: CGFloat? = nil
    ) -> CGFloat {
        var value = base * CGFloat(AppZoom.clamp(scale))
        if let minVal { value = Swift.max(minVal, value) }
        if let maxVal { value = Swift.min(maxVal, value) }
        return value.rounded()
    }

    static func font(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        scale: Double
    ) -> Font {
        .system(size: Self.size(size, scale: scale), weight: weight, design: design)
    }

    static func font(
        _ style: AnotAITextStyle,
        weight: Font.Weight? = nil,
        design: Font.Design = .default,
        scale: Double
    ) -> Font {
        .system(
            size: Self.size(style.baseSize, scale: scale),
            weight: weight ?? style.defaultWeight,
            design: design
        )
    }
}

private struct ScaledExplicitFontModifier: ViewModifier {
    @Environment(\.uiScale) private var uiScale
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    let monospacedDigit: Bool

    func body(content: Content) -> some View {
        let base = UIScale.font(size: size, weight: weight, design: design, scale: uiScale)
        content.font(monospacedDigit ? base.monospacedDigit() : base)
    }
}

private struct ScaledTextStyleModifier: ViewModifier {
    @Environment(\.uiScale) private var uiScale
    let style: AnotAITextStyle
    let weight: Font.Weight?
    let design: Font.Design
    let monospacedDigit: Bool

    func body(content: Content) -> some View {
        let base = UIScale.font(style, weight: weight, design: design, scale: uiScale)
        content.font(monospacedDigit ? base.monospacedDigit() : base)
    }
}

extension View {
    func anotaiFont(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        monospacedDigit: Bool = false
    ) -> some View {
        modifier(ScaledExplicitFontModifier(
            size: size,
            weight: weight,
            design: design,
            monospacedDigit: monospacedDigit
        ))
    }

    func anotaiTextStyle(
        _ style: AnotAITextStyle,
        weight: Font.Weight? = nil,
        design: Font.Design = .default,
        monospacedDigit: Bool = false
    ) -> some View {
        modifier(ScaledTextStyleModifier(
            style: style,
            weight: weight,
            design: design,
            monospacedDigit: monospacedDigit
        ))
    }
}
