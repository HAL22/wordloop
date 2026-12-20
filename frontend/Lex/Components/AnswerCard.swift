import SwiftUI

struct AnswerCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    let text: String
    let isSelected: Bool
    let isRevealed: Bool
    let isCorrect: Bool
    var index: Int? = nil
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: 12) {
                if let index {
                    Text(answerLabel(index))
                        .lexFont(LexTypography.caption(12))
                        .foregroundStyle(
                            (isSelected && !isRevealed) || (isRevealed && isCorrect)
                                ? LexColors.action(for: colorScheme, contrast: contrast)
                                : LexColors.secondaryText(for: colorScheme, contrast: contrast)
                        )
                        .frame(width: 26, height: 26)
                        .background(letterFill, in: Circle())
                        .accessibilityHidden(true)
                }
                Text(text)
                    .lexFont(LexTypography.body(17))
                    .foregroundStyle(tone)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                if isRevealed && isCorrect {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(tone)
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 18)
            .background {
                RoundedRectangle(cornerRadius: LexTheme.blockCornerRadius, style: .continuous)
                    .fill(fill)
                    .overlay {
                        RoundedRectangle(cornerRadius: LexTheme.blockCornerRadius, style: .continuous)
                            .strokeBorder(border, lineWidth: isRevealed && isCorrect ? 1 : 0.5)
                    }
            }
        }
        .buttonStyle(LexPressStyle())
        .disabled(isRevealed)
    }

    private var tone: Color {
        let ink = LexColors.primaryText(for: colorScheme, contrast: contrast)
        if isRevealed && isCorrect { return LexColors.action(for: colorScheme, contrast: contrast) }
        if isRevealed && isSelected { return LexColors.secondaryText(for: colorScheme, contrast: contrast) }
        if isRevealed { return ink.opacity(0.38) }
        if isSelected { return LexColors.action(for: colorScheme, contrast: contrast) }
        return ink
    }

    private func answerLabel(_ index: Int) -> String {
        let labels = ["A", "B", "C", "D", "E", "F"]
        return labels.indices.contains(index) ? labels[index] : "\(index + 1)"
    }

    private var letterFill: Color {
        if (isSelected && !isRevealed) || (isRevealed && isCorrect) {
            return LexColors.actionSurface(for: colorScheme, contrast: contrast)
        }
        return LexColors.quietFill(for: colorScheme, contrast: contrast)
    }

    private var fill: Color {
        let card = LexColors.card(for: colorScheme, contrast: contrast)
        if isRevealed && isCorrect {
            return LexColors.actionSurface(for: colorScheme, contrast: contrast)
        }
        if isSelected && !isRevealed { return LexColors.actionSurface(for: colorScheme, contrast: contrast) }
        if isRevealed && isSelected { return card.opacity(0.82) }
        if isRevealed && !isCorrect && !isSelected { return card.opacity(0.55) }
        return card
    }

    private var border: Color {
        if isRevealed && isCorrect { return LexColors.action(for: colorScheme, contrast: contrast).opacity(0.7) }
        if isSelected && !isRevealed { return LexColors.action(for: colorScheme, contrast: contrast).opacity(0.8) }
        return LexColors.hairline(for: colorScheme, contrast: contrast)
    }
}

/// Choices in a stable mixed order. The keyed answer is not left in the slot the model wrote.
struct ShuffledAnswerList: View {
    let answers: [String]
    let seed: String
    let selectedAnswer: String?
    let revealed: Bool
    let correctAnswer: String?
    let onTap: (String) -> Void

    private var ordered: [String] {
        guard answers.count > 1 else { return answers }
        var generator = StableGenerator(seed: seed)
        return answers.shuffled(using: &generator)
    }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(ordered.enumerated()), id: \.offset) { index, answer in
                AnswerCard(
                    text: answer,
                    isSelected: selectedAnswer == answer,
                    isRevealed: revealed,
                    isCorrect: correctAnswer?.caseInsensitiveCompare(answer) == .orderedSame,
                    index: index
                ) {
                    onTap(answer)
                }
            }
        }
    }
}

private struct StableGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: String) {
        var hash: UInt64 = 0x84222325CBF29CE4
        for byte in seed.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x100000001B3
        }
        state = hash == 0 ? 0x9E3779B97F4A7C15 : hash
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

#Preview {
    AnswerCard(text: "Lasting for a very short time", isSelected: true, isRevealed: false, isCorrect: true) {}
        .padding()
}
