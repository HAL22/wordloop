import SwiftUI

struct WordDetailView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(AppStore.self) private var store
    let word: WordItem
    @State private var activeQuiz: QuizSession?

    private var displayed: WordItem {
        store.word(id: word.id) ?? word
    }

    private var availableQuiz: QuizItem? {
        store.unlockedQuizzes(for: displayed.id).first { !isMissingWordQuiz($0.type) }
    }

    private var fading: Bool {
        displayed.state == .fragile || displayed.state == .recovery
    }

    var body: some View {
        ZStack {
            AtmosphericBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: LexTheme.sectionSpacing) {
                    WordPage(
                        word: displayed.word,
                        pronunciation: displayed.pronunciation,
                        sentence: displayed.context,
                        definition: displayed.definition,
                        pending: displayed.definition.isEmpty
                            ? "Lex is sitting with this word. The meaning will appear here in a moment."
                            : nil,
                        aside: displayed.memoryInsight,
                        slipping: fading
                    )

                    if let status = statusNote, !displayed.definition.isEmpty {
                        Text(status)
                            .lexFont(LexTypography.caption(14))
                            .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !otherUsages.isEmpty {
                        VStack(alignment: .leading, spacing: 16) {
                            sectionLabel("MORE WAYS TO USE IT")
                            ForEach(otherUsages, id: \.self) { line in
                                if MarkedSentence.marks(displayed.word, in: line) {
                                    MarkedSentence(sentence: line, word: displayed.word, size: 18, slipping: fading)
                                } else {
                                    Text(line)
                                        .lexFont(LexTypography.editorial(18))
                                        .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }

                    if !displayed.emotionalAssociation.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            sectionLabel("A MEMORY CUE")
                            Text(displayed.emotionalAssociation)
                                .lexFont(LexTypography.body(17))
                                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.horizontal, LexTheme.horizontalPadding)
                .padding(.bottom, 40)
                .lexReadableColumn()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let quiz = availableQuiz {
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(LexColors.hairline(for: colorScheme, contrast: contrast))
                        .frame(height: 0.5)
                    LexPrimaryButton(title: "Practice this word") {
                        LexHaptics.tap()
                        activeQuiz = QuizSession(word: displayed, quiz: quiz)
                    }
                    .padding(.horizontal, LexTheme.horizontalPadding)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
                    .frame(maxWidth: 680)
                }
                .frame(maxWidth: .infinity)
                .background(LexColors.background(for: colorScheme, contrast: contrast).ignoresSafeArea(edges: .bottom))
            }
        }
        .lexScreenChrome()
        .navigationDestination(item: $activeQuiz) { session in
            QuizExperienceView(quiz: session.quiz, word: session.word)
        }
    }

    private var otherUsages: [String] {
        displayed.exampleUsages.filter { usage in
            guard !usage.isEmpty else { return false }
            if let context = displayed.context, context.caseInsensitiveCompare(usage) == .orderedSame {
                return false
            }
            return true
        }
    }

    private var statusNote: String? {
        if displayed.learningAssetsStatus == "pending" {
            return "Reminders are still being prepared."
        }
        if displayed.learningAssetsStatus == "failed" {
            return "Reminders didn’t finish. You can save the word again."
        }
        return nil
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .lexFont(LexTypography.section(11))
            .tracking(1)
            .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
    }
}

#Preview {
    NavigationStack {
        WordDetailView(word: MockData.serendipity)
            .environment(AppStore())
    }
}
