import SwiftUI

enum LexColors {
    /// Warm charcoal used for fixed light-appearance chrome.
    static let ink = Color(hex: 0x2C302A)
    /// The night page, softened slightly so raised surfaces have room to read.
    static let graphite = Color(hex: 0x171A17)
    /// Daytime page with a quiet paper warmth.
    static let paper = Color(hex: 0xF8F7F2)

    static func background(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        switch (scheme, contrast) {
        case (.dark, _): Color(hex: 0x171A17)
        default: Color(hex: 0xF8F7F2)
        }
    }

    static func primaryText(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(hex: 0xFFFFFF)
        case (.dark, _): Color(hex: 0xECEDE5)
        case (_, .increased): Color(hex: 0x171A17)
        default: Color(hex: 0x2C302A)
        }
    }

    static func secondaryText(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(hex: 0xF1F2EC)
        case (.dark, _): Color(hex: 0xAFB3A9)
        case (_, .increased): Color(hex: 0x3A4038)
        default: Color(hex: 0x777A70)
        }
    }

    /// Lex’s restrained botanical accent for primary actions and active navigation.
    static func action(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(hex: 0xD2E8C3)
        case (.dark, _): Color(hex: 0xB2C99F)
        case (_, .increased): Color(hex: 0x25452D)
        default: Color(hex: 0x4E6B53)
        }
    }

    static func onAction(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: 0x1B2119) : Color(hex: 0xFFFFFF)
    }

    static func actionSurface(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(hex: 0x344331)
        case (.dark, _): Color(hex: 0x242B22)
        case (_, .increased): Color(hex: 0xE2EBDD)
        default: Color(hex: 0xEDF1E8)
        }
    }

    /// Kept words use Lex’s botanical accent; slipping words keep their separate warm cue.
    static func pen(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        action(for: scheme, contrast: contrast)
    }

    static func slipping(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(hex: 0xFFD6D2)
        case (.dark, _): Color(hex: 0xF0C8C4)
        case (_, .increased): Color(hex: 0x4A1C1A)
        default: Color(hex: 0x6E2E2A)
        }
    }

    /// A word still arriving. Secondary ink, so the underline stays the only mark on a settled word.
    static func unsettled(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        secondaryText(for: scheme, contrast: contrast)
    }

    static func quietFill(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(hex: 0x3C413B)
        case (.dark, _): Color(hex: 0x232722)
        case (_, .increased): Color(hex: 0xE6E5DD)
        default: Color(hex: 0xF0EFE9)
        }
    }

    static func secondaryBackground(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        quietFill(for: scheme, contrast: contrast)
    }

    static func card(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        quietFill(for: scheme, contrast: contrast)
    }

    static func hairline(for scheme: ColorScheme, contrast: ColorSchemeContrast = .standard) -> Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(hex: 0x62685F)
        case (.dark, _): Color(hex: 0x343A33)
        case (_, .increased): Color(hex: 0x8A8D83)
        default: Color(hex: 0xE4E3DC)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(red: red, green: green, blue: blue)
    }
}
