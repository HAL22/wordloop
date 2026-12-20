import SwiftUI
import UIKit

struct LexFontSpec: Equatable {
    var size: CGFloat
    var weight: Font.Weight
    var design: Font.Design
    var relativeTo: Font.TextStyle
}

enum LexTypography {
    /// New York, the system serif. Used for the word, the sentence, and the greeting.
    static func display(_ size: CGFloat = 42, weight: Font.Weight = .regular) -> LexFontSpec {
        LexFontSpec(size: size, weight: weight, design: .serif, relativeTo: textStyle(for: size))
    }

    static func page(_ size: CGFloat = 34) -> LexFontSpec {
        LexFontSpec(size: size, weight: .regular, design: .serif, relativeTo: textStyle(for: size))
    }

    /// San Francisco page title. Used for the greeting and screen titles.
    static func pageTitle(_ size: CGFloat = 34) -> LexFontSpec {
        LexFontSpec(size: size, weight: .semibold, design: .default, relativeTo: textStyle(for: size))
    }

    static func headline(_ size: CGFloat = 28) -> LexFontSpec {
        LexFontSpec(size: size, weight: .regular, design: .serif, relativeTo: textStyle(for: size))
    }

    static func title(_ size: CGFloat = 22) -> LexFontSpec {
        LexFontSpec(size: size, weight: .regular, design: .serif, relativeTo: textStyle(for: size))
    }

    static func body(_ size: CGFloat = 17, weight: Font.Weight = .regular, design: Font.Design = .default) -> LexFontSpec {
        LexFontSpec(size: size, weight: weight, design: design, relativeTo: textStyle(for: size))
    }

    static func caption(_ size: CGFloat = 13) -> LexFontSpec {
        LexFontSpec(size: size, weight: .medium, design: .default, relativeTo: textStyle(for: size))
    }

    static func editorial(_ size: CGFloat = 19) -> LexFontSpec {
        LexFontSpec(size: size, weight: .regular, design: .serif, relativeTo: textStyle(for: size))
    }

    static func section(_ size: CGFloat = 12) -> LexFontSpec {
        LexFontSpec(size: size, weight: .medium, design: .default, relativeTo: textStyle(for: size))
    }

    static func label(_ size: CGFloat = 11) -> LexFontSpec {
        LexFontSpec(size: size, weight: .medium, design: .default, relativeTo: textStyle(for: size))
    }

    /// Maps a default point size onto the text style whose Dynamic Type curve it should follow.
    private static func textStyle(for size: CGFloat) -> Font.TextStyle {
        switch size {
        case ..<12: .caption2
        case ..<13: .caption
        case ..<15: .footnote
        case ..<16: .subheadline
        case ..<17: .callout
        case ..<20: .body
        case ..<23: .title3
        case ..<28: .title2
        case ..<34: .title
        default: .largeTitle
        }
    }
}

struct LexScaledFont: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight
    let spec: LexFontSpec

    func body(content: Content) -> some View {
        content.font(Font(uiFont))
    }

    private var uiFont: UIFont {
        LexFontResolver.uiFont(spec: spec, dynamicTypeSize: dynamicTypeSize, legibilityWeight: legibilityWeight)
    }
}

enum LexFontResolver {
    static func uiFont(spec: LexFontSpec, dynamicTypeSize: DynamicTypeSize, legibilityWeight: LegibilityWeight?) -> UIFont {
        let weight = boosted(spec.weight, legibilityWeight: legibilityWeight)
        let baseDescriptor = UIFont.systemFont(ofSize: spec.size, weight: weight.uiKit).fontDescriptor
        let descriptor = baseDescriptor.withDesign(spec.design.uiKit) ?? baseDescriptor
        let base = UIFont(descriptor: descriptor, size: spec.size)
        let traits = UITraitCollection(preferredContentSizeCategory: dynamicTypeSize.contentSizeCategory)
        return UIFontMetrics(forTextStyle: spec.relativeTo.uiKit).scaledFont(for: base, compatibleWith: traits)
    }

    static func scaledValue(_ value: CGFloat, textStyle: UIFont.TextStyle, dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: dynamicTypeSize.contentSizeCategory)
        return UIFontMetrics(forTextStyle: textStyle).scaledValue(for: value, compatibleWith: traits)
    }

    private static func boosted(_ weight: Font.Weight, legibilityWeight: LegibilityWeight?) -> Font.Weight {
        guard legibilityWeight == .bold else { return weight }
        switch weight {
        case .ultraLight, .thin, .light, .regular:
            return .semibold
        case .medium, .semibold:
            return .bold
        case .bold:
            return .heavy
        default:
            return .black
        }
    }
}

private struct LexLineLimit: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var limit: Int?

    func body(content: Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize || limit == nil {
            content
        } else {
            content.lineLimit(limit)
        }
    }
}

extension View {
    func lexFont(_ spec: LexFontSpec) -> some View {
        modifier(LexScaledFont(spec: spec))
    }

    /// Keeps a limit at the default text size and lets the text wrap at accessibility sizes.
    func lexLineLimit(_ limit: Int?) -> some View {
        modifier(LexLineLimit(limit: limit))
    }
}

struct LexTextStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let style: Style

    enum Style {
        case display, headline, title, body, caption, editorial
    }

    func body(content: Content) -> some View {
        content
            .lexFont(spec)
            .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
    }

    private var spec: LexFontSpec {
        switch style {
        case .display: LexTypography.display()
        case .headline: LexTypography.headline()
        case .title: LexTypography.title()
        case .body: LexTypography.body()
        case .caption: LexTypography.caption()
        case .editorial: LexTypography.editorial()
        }
    }
}

extension View {
    func lexText(_ style: LexTextStyle.Style) -> some View {
        modifier(LexTextStyle(style: style))
    }
}

private extension Font.Weight {
    var uiKit: UIFont.Weight {
        switch self {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        case .black: .black
        default: .regular
        }
    }
}

private extension Font.Design {
    var uiKit: UIFontDescriptor.SystemDesign {
        switch self {
        case .serif: .serif
        case .rounded: .rounded
        case .monospaced: .monospaced
        default: .default
        }
    }
}

private extension Font.TextStyle {
    var uiKit: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .body: .body
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

extension DynamicTypeSize {
    var contentSizeCategory: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        default: .large
        }
    }
}
