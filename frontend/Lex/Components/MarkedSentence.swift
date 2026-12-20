import SwiftUI

struct PhraseToken: Identifiable, Hashable {
    let id: String
    let display: String
    let core: String

    static func tokenize(_ text: String) -> [PhraseToken] {
        var tokens: [PhraseToken] = []
        var index = text.startIndex
        var count = 0
        while index < text.endIndex {
            if text[index].isWhitespace || text[index].isNewline {
                index = text.index(after: index)
                continue
            }
            let start = index
            while index < text.endIndex, !(text[index].isWhitespace || text[index].isNewline) {
                index = text.index(after: index)
            }
            let display = String(text[start..<index])
            let core = display.trimmingCharacters(in: .punctuationCharacters)
            if !core.isEmpty {
                tokens.append(PhraseToken(id: "\(count)-\(core)", display: display, core: core))
                count += 1
            }
        }
        return tokens
    }
}

struct MarkedSentence: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let sentence: String
    var word: String = ""
    var size: CGFloat = 22
    var lineLimit: Int? = nil
    var slipping: Bool = false
    /// New York for a sentence you are reading. San Francisco for a sentence in a list.
    var serif: Bool = true
    var onSelect: ((String) -> Void)? = nil

    private var ink: Color { LexColors.primaryText(for: colorScheme, contrast: contrast) }
    private var mark: Color {
        slipping
            ? LexColors.slipping(for: colorScheme, contrast: contrast)
            : LexColors.pen(for: colorScheme, contrast: contrast)
    }

    var body: some View {
        if let onSelect {
            SentenceFlow(spacing: 2) {
                ForEach(PhraseToken.tokenize(sentence)) { token in
                    wordButton(token, onSelect: onSelect)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(attributed)
                .lineSpacing(size >= 32 ? 8 : (size >= 24 ? 6 : 3))
                .lexLineLimit(lineLimit)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(accessibilityLabel)
        }
    }

    private func wordButton(_ token: PhraseToken, onSelect: @escaping (String) -> Void) -> some View {
        let kept = isKept(token.core)
        return Button {
            if reduceMotion {
                onSelect(token.core.savedForm)
            } else {
                withAnimation(LexTheme.springAnimation) {
                    onSelect(token.core.savedForm)
                }
            }
        }         label: {
            Text(token.display)
                .lexFont(readingFont(weight: kept ? .semibold : .regular))
                .foregroundStyle(kept ? mark : ink)
                .padding(.horizontal, 3)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .frame(minHeight: 44)
                .background(alignment: .bottom) {
                    Rectangle()
                        .fill(kept ? mark : Color.clear)
                        .frame(height: 2)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(kept ? "\(token.display), kept" : token.display)
        .accessibilityAddTraits(kept ? .isSelected : [])
        .accessibilityHint("Keeps this word")
    }

    private var attributed: AttributedString {
        let tokens = PhraseToken.tokenize(sentence)
        var result = AttributedString()
        var index = sentence.startIndex
        for token in tokens {
            guard let found = sentence.range(of: token.display, range: index..<sentence.endIndex) else { continue }
            if index < found.lowerBound {
                result += piece(String(sentence[index..<found.lowerBound]), kept: false)
            }
            result += piece(token.display, kept: isKept(token.core))
            index = found.upperBound
        }
        if index < sentence.endIndex {
            result += piece(String(sentence[index...]), kept: false)
        }
        return result
    }

    private func piece(_ string: String, kept: Bool) -> AttributedString {
        let resolved = Font(
            LexFontResolver.uiFont(
                spec: readingFont(weight: kept ? .semibold : .regular),
                dynamicTypeSize: dynamicTypeSize,
                legibilityWeight: legibilityWeight
            )
        )
        var text = AttributedString(string)
        text.font = resolved
        text.foregroundColor = kept ? mark : ink
        if kept {
            text.underlineStyle = .thick
        }
        return text
    }

    private func readingFont(weight: Font.Weight = .regular) -> LexFontSpec {
        var spec = serif ? LexTypography.editorial(size) : LexTypography.body(size)
        spec.weight = weight
        return spec
    }

    private func isKept(_ core: String) -> Bool {
        !word.isEmpty && core.caseInsensitiveCompare(word) == .orderedSame
    }

    private var accessibilityLabel: String {
        guard !word.isEmpty, PhraseToken.tokenize(sentence).contains(where: { isKept($0.core) }) else {
            return sentence
        }
        if slipping {
            return "\(sentence). \(word) is slipping."
        }
        return "\(sentence). Kept word, \(word)."
    }

    static func marks(_ word: String, in sentence: String) -> Bool {
        let line = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        let kept = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !kept.isEmpty else { return false }
        guard line.caseInsensitiveCompare(kept) != .orderedSame else { return false }
        return PhraseToken.tokenize(line).contains { $0.core.caseInsensitiveCompare(kept) == .orderedSame }
    }
}

struct PhraseWordPicker: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    let sentence: String
    let selectedWord: String
    let onSelect: (String) -> Void

    private var tokens: [PhraseToken] { PhraseToken.tokenize(sentence) }

    var body: some View {
        if tokens.count > 1 {
            VStack(alignment: .leading, spacing: 8) {
                Text(selectedWord.isEmpty ? "Tap the word to keep" : "Keeping “\(selectedWord)”")
                    .lexFont(LexTypography.body(16))
                    .foregroundStyle(
                        selectedWord.isEmpty
                            ? LexColors.primaryText(for: colorScheme, contrast: contrast)
                            : LexColors.secondaryText(for: colorScheme, contrast: contrast)
                    )
                ScrollView {
                    MarkedSentence(sentence: sentence, word: selectedWord, size: 18, onSelect: onSelect)
                }
                .frame(maxHeight: 148)
            }
        }
    }
}

private struct SentenceFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, point) in result.origins.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                proposal: .unspecified
            )
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (origins: [CGPoint], size: CGSize) {
        let maxWidth = proposal.width ?? .infinity
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var width: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            width = max(width, x)
        }
        return (origins, CGSize(width: width, height: y + rowHeight))
    }
}
