import SwiftUI

struct QuizExperienceView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store

    var quiz: QuizItem?
    var word: WordItem?
    var question: QuizQuestion?

    @State private var activeQuiz: QuizItem?
    @State private var followUpQuiz: QuizItem?
    @State private var continueIsFollowUp = false
    @State private var selectedAnswer: String?
    @State private var revealed = false
    @State private var wasCorrect = false
    @State private var correctAnswer: String?
    @State private var startedAt = Date()
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private var currentQuiz: QuizItem? { activeQuiz ?? quiz }

    private var prompt: String {
        currentQuiz?.question ?? question?.prompt ?? ""
    }

    private var resolvedCorrect: String? {
        correctAnswer ?? currentQuiz?.correctAnswer ?? question.flatMap { $0.options[safe: $0.correctIndex] }
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                AtmosphericBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(spacing: 10) {
                                Text("QUICK RECALL")
                                    .lexFont(LexTypography.section(11))
                                    .tracking(1.1)
                                    .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                                Rectangle()
                                    .fill(LexColors.hairline(for: colorScheme, contrast: contrast))
                                    .frame(height: 0.5)
                            }
                            .accessibilityElement(children: .combine)
                            if showsWord, let word {
                                MarkedSentence(sentence: word.word, word: word.word, size: 28)
                            }
                            Text(prompt)
                                .lexFont(LexTypography.editorial(26))
                                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                                .lineSpacing(6)
                                .fixedSize(horizontal: false, vertical: true)
                            if isSubmitting {
                                ProgressView()
                                    .controlSize(.small)
                            }
                        }

                        Spacer(minLength: 28)

                        ShuffledAnswerList(
                            answers: currentQuiz?.answers ?? question?.options ?? [],
                            seed: currentQuiz?.id ?? question?.id ?? prompt,
                            selectedAnswer: selectedAnswer,
                            revealed: revealed,
                            correctAnswer: resolvedCorrect
                        ) { option in
                            Task { await choose(option) }
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .lexFont(LexTypography.caption(14))
                                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                        }

                        if revealed {
                            VStack(spacing: 14) {
                                Text(afterword)
                                    .lexFont(LexTypography.body(17))
                                    .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if followUpQuiz != nil {
                                    LexPrimaryButton(title: continueIsFollowUp ? "One More Look" : "Continue") {
                                        beginFollowUp()
                                    }
                                } else {
                                    LexPrimaryButton(title: "Done") {
                                        dismiss()
                                    }
                                }
                            }
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                    }
                    .padding(.horizontal, LexTheme.horizontalPadding)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height - 8, alignment: .top)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .lexScreenChrome()
        .onAppear {
            if activeQuiz == nil { activeQuiz = quiz }
            startedAt = Date()
        }
    }

    private var afterword: String {
        if followUpQuiz != nil {
            if continueIsFollowUp {
                return wasCorrect
                    ? "Held — one more quiet look, to be sure."
                    : "Not this time — one more quiet look."
            }
            return wasCorrect ? "Held." : "Not this time."
        }
        return wasCorrect ? "Held." : "Not this time — it’ll return gently."
    }

    private var showsWord: Bool {
        !isMissingWordQuiz(currentQuiz?.type ?? question?.type.rawValue ?? "")
    }

    private func choose(_ option: String) async {
        guard !revealed, !isSubmitting else { return }
        isSubmitting = true
        LexHaptics.tap()
        withAnimation(LexTheme.springAnimation) {
            selectedAnswer = option
        }
        if let quiz = currentQuiz {
            do {
                let elapsed = Date().timeIntervalSince(startedAt)
                let result = try await store.submitQuiz(quiz, answer: option, responseTime: elapsed)
                correctAnswer = result.correctAnswer
                wasCorrect = result.correct
                if let followUp = result.followUp, !isMissingWordQuiz(followUp.type) {
                    followUpQuiz = QuizItem(dto: followUp, wordId: quiz.wordId)
                    continueIsFollowUp = true
                } else {
                    followUpQuiz = nil
                    continueIsFollowUp = false
                }
                LexHaptics.soft()
                withAnimation(LexTheme.gentleAnimation) {
                    revealed = true
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isSubmitting = false
        } else {
            wasCorrect = resolvedCorrect?.caseInsensitiveCompare(option) == .orderedSame
            LexHaptics.soft()
            isSubmitting = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(LexTheme.gentleAnimation) {
                    revealed = true
                }
            }
        }
    }

    private func beginFollowUp() {
        guard let next = followUpQuiz else { return }
        LexHaptics.tap()
        withAnimation(LexTheme.gentleAnimation) {
            activeQuiz = next
            followUpQuiz = nil
            selectedAnswer = nil
            revealed = false
            wasCorrect = false
            correctAnswer = nil
            errorMessage = nil
            startedAt = Date()
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

#Preview {
    NavigationStack {
        QuizExperienceView(question: MockData.recognitionQuiz)
            .environment(AppStore())
    }
}
