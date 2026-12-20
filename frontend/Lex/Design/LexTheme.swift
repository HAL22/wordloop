import SwiftUI

enum LexTheme {
    static let cornerRadius: CGFloat = 14
    static let cardCornerRadius: CGFloat = 18
    static let blockCornerRadius: CGFloat = 14
    static let pillCornerRadius: CGFloat = 999
    static let horizontalPadding: CGFloat = 20
    static let sectionSpacing: CGFloat = 34
    static let cardPadding: CGFloat = 22

    static let springAnimation = Animation.spring(response: 0.42, dampingFraction: 0.84)
    static let gentleAnimation = Animation.easeInOut(duration: 0.32)
}

struct PaperCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    var padding: CGFloat = LexTheme.cardPadding
    var cornerRadius: CGFloat = LexTheme.cardCornerRadius

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(LexColors.card(for: colorScheme, contrast: contrast))
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(LexColors.hairline(for: colorScheme, contrast: contrast), lineWidth: 0.5)
                    }
            }
    }
}

struct LexPressStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: LexTheme.blockCornerRadius, style: .continuous)
                    .fill(configuration.isPressed ? LexColors.quietFill(for: colorScheme, contrast: contrast) : Color.clear)
            }
            .animation(LexTheme.gentleAnimation, value: configuration.isPressed)
    }
}

struct LexPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(LexColors.onAction(for: colorScheme))
            .padding(.horizontal, compact ? 16 : 20)
            .frame(minHeight: compact ? 46 : 56)
            .background {
                RoundedRectangle(cornerRadius: LexTheme.blockCornerRadius, style: .continuous)
                    .fill(LexColors.action(for: colorScheme, contrast: contrast))
            }
            .overlay {
                RoundedRectangle(cornerRadius: LexTheme.blockCornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.12 : 0.08), lineWidth: 1)
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(LexTheme.gentleAnimation, value: configuration.isPressed)
    }
}

struct LexMark: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var size: CGFloat = 32

    private var scaled: CGFloat {
        LexFontResolver.scaledValue(size, textStyle: .title2, dynamicTypeSize: dynamicTypeSize)
    }

    var body: some View {
        Image("LexAppIcon")
            .resizable()
            .interpolation(.high)
            .frame(width: scaled, height: scaled)
            .clipShape(RoundedRectangle(cornerRadius: scaled * 0.2237, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: scaled * 0.2237, style: .continuous)
                    .strokeBorder(Color.black.opacity(colorScheme == .dark ? 0.4 : 0.08), lineWidth: 0.5)
            }
            .accessibilityLabel("Lex")
    }
}

struct LexPrimaryButton: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let title: String
    var isLoading = false
    var isEnabled = true
    var compact = false
    var fillsWidth = true
    let action: () -> Void

    private var buttonInk: Color { LexColors.onAction(for: colorScheme) }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(buttonInk)
                }
                Text(title)
                    .lexFont(LexTypography.body(compact ? 16 : 17, weight: .semibold))
            }
            .foregroundStyle(buttonInk)
            .frame(maxWidth: fillsWidth && !compact ? .infinity : nil)
        }
        .buttonStyle(LexPrimaryButtonStyle(compact: compact))
        .disabled(!isEnabled || isLoading)
    }
}

struct LexSectionLabel: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let title: String

    var body: some View {
        Text(title)
            .lexFont(LexTypography.caption(13))
            .tracking(0.6)
            .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
    }
}

struct LexStatusLine: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .lexFont(LexTypography.body(22))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
            Text(message)
                .lexFont(LexTypography.body(16))
                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }
}

struct LexEmptyState: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .lexFont(LexTypography.body(28))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
            Text(message)
                .lexFont(LexTypography.body(17))
                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(symbol)
    }
}

struct LexNotice: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let message: String
    var onDismiss: () -> Void

    var body: some View {
        Button(action: onDismiss) {
            HStack(alignment: .top, spacing: 12) {
                Text(message)
                    .lexFont(LexTypography.body(15))
                    .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                    .padding(.top, 2)
            }
            .padding(16)
            .background {
                RoundedRectangle(cornerRadius: LexTheme.blockCornerRadius, style: .continuous)
                    .fill(LexColors.quietFill(for: colorScheme, contrast: contrast))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dismiss. \(message)")
    }
}

extension View {
    func paperCard(padding: CGFloat = LexTheme.cardPadding, cornerRadius: CGFloat = LexTheme.cardCornerRadius) -> some View {
        modifier(PaperCardModifier(padding: padding, cornerRadius: cornerRadius))
    }

    func lexScreenChrome() -> some View {
        toolbarBackground(.hidden, for: .navigationBar)
            .toolbarTitleDisplayMode(.inline)
    }

    func lexReadableColumn() -> some View {
        frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
    }
}
