import SwiftUI

struct WordPage: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    let word: String
    var pronunciation: String = ""
    var sentence: String?
    var definition: String = ""
    var pending: String?
    var aside: String?
    var slipping: Bool = false

    private var ink: Color { LexColors.primaryText(for: colorScheme, contrast: contrast) }
    private var secondary: Color { LexColors.secondaryText(for: colorScheme, contrast: contrast) }

    private var line: String? {
        let trimmed = sentence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private var showsSentence: Bool {
        guard let line else { return false }
        return MarkedSentence.marks(word, in: line)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            VStack(alignment: .leading, spacing: 8) {
                Text(word)
                    .lexFont(LexTypography.display(56))
                    .foregroundStyle(ink)
                    .underline(true, color: slipping
                        ? LexColors.slipping(for: colorScheme, contrast: contrast)
                        : LexColors.action(for: colorScheme, contrast: contrast))
                    .fixedSize(horizontal: false, vertical: true)

                hearRow
            }

            if showsSentence, let line {
                VStack(alignment: .leading, spacing: 12) {
                    sectionLabel("FROM YOUR READING")
                    MarkedSentence(sentence: line, word: word, size: 24, slipping: slipping)
                }
            }

            if !definition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    sectionLabel("MEANING")
                    Text(definition)
                        .lexFont(LexTypography.editorial(20))
                        .foregroundStyle(ink)
                        .lineSpacing(8)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let pending, !pending.isEmpty {
                Text(pending)
                    .lexFont(LexTypography.body(17))
                    .foregroundStyle(secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let aside = visibleAside {
                Text(aside)
                    .lexFont(LexTypography.body(17))
                    .foregroundStyle(secondary)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var hearRow: some View {
        HStack(spacing: 12) {
            if !pronunciation.isEmpty {
                Text(pronunciation)
                    .lexFont(LexTypography.caption(15))
                    .foregroundStyle(secondary)
            }
            Button {
                LexHaptics.tap()
                SpeechService.speak(word)
            } label: {
                Label("Hear it", systemImage: "speaker.wave.2")
                    .lexFont(LexTypography.body(16))
                    .foregroundStyle(ink)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hear \(word)")
        }
    }

    private var visibleAside: String? {
        guard let aside else { return nil }
        let trimmed = aside.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let line, trimmed.caseInsensitiveCompare(line) == .orderedSame { return nil }
        if !definition.isEmpty, trimmed.caseInsensitiveCompare(definition) == .orderedSame { return nil }
        if trimmed.caseInsensitiveCompare(word) == .orderedSame { return nil }
        if !pronunciation.isEmpty, trimmed.caseInsensitiveCompare(pronunciation) == .orderedSame { return nil }
        return trimmed
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .lexFont(LexTypography.section(11))
            .tracking(1)
            .foregroundStyle(secondary)
    }
}
