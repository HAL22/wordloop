import SwiftUI

struct OnboardingFlowView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AuthSession.self) private var auth
    @Environment(AppStore.self) private var store
    @Environment(OnboardingCoordinator.self) private var onboarding

    @State private var beat: OnboardingBeat = .capture
    @State private var quizIndex: Int?
    @State private var rhythm: ReminderFrequency = OnboardingPreferences.rhythm
    @State private var phrase = ""
    @State private var selectedWord = ""
    @State private var preview: WordPreviewDTO?
    @State private var selectedAnswer: String?
    @State private var revealed = false
    @State private var isSaving = false
    @State private var showSignIn = false
    @State private var errorMessage: String?
    @FocusState private var phraseFocused: Bool

    private var quizCount: Int { preview?.quizzes.count ?? 0 }

    private var sliderIndex: Int {
        if let quizIndex { return 2 + quizIndex }
        return beat.rawValue
    }

    private var progressStage: String {
        if quizIndex != nil { return "quiz" }
        return beat.stageName
    }

    private var keptLine: String? {
        let line = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        let word = selectedWord.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !word.isEmpty else { return nil }
        guard line.localizedCaseInsensitiveContains(word),
              line.caseInsensitiveCompare(word) != .orderedSame else { return nil }
        return line
    }

    var body: some View {
        ZStack {
            AtmosphericBackground()
            VStack(spacing: 0) {
                topBar
                GeometryReader { proxy in
                    ScrollView(showsIndicators: false) {
                        stepContent
                            .padding(.horizontal, LexTheme.horizontalPadding)
                            .padding(.vertical, 28)
                            .lexReadableColumn()
                            .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .center)
                            .id(sliderIndex)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
                if let errorMessage {
                    LexNotice(message: errorMessage) {
                        self.errorMessage = nil
                    }
                    .padding(.horizontal, LexTheme.horizontalPadding)
                    .padding(.bottom, 8)
                }
                footer
            }
        }
        .onChange(of: phrase) { _, newValue in
            let parts = PhraseToken.tokenize(newValue)
            if parts.count == 1 {
                selectedWord = parts[0].core.savedForm
            } else if !parts.contains(where: { $0.core.caseInsensitiveCompare(selectedWord) == .orderedSame }) {
                selectedWord = ""
            }
        }
        .onAppear {
            OnboardingProgress.enter(progressStage, quizIndex: quizIndex, signedIn: auth.isSignedIn)
        }
        .onChange(of: progressStage) { _, stage in
            OnboardingProgress.enter(stage, quizIndex: quizIndex, signedIn: auth.isSignedIn)
        }
        .onChange(of: quizIndex) { _, index in
            guard progressStage == "quiz" else { return }
            OnboardingProgress.enter("quiz", quizIndex: index, signedIn: auth.isSignedIn)
        }
        .onChange(of: auth.isSignedIn) { _, signedIn in
            if signedIn {
                Task { await OnboardingProgress.flush(signedIn: true) }
            }
            guard signedIn, showSignIn else { return }
            showSignIn = false
            Task { await runPreview() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .background else { return }
            Task { await OnboardingProgress.flush(signedIn: auth.isSignedIn) }
        }
        .fullScreenCover(isPresented: $showSignIn) {
            ZStack(alignment: .topTrailing) {
                LoginView(startsAtForm: true)
                Button("Close") {
                    showSignIn = false
                }
                .lexFont(LexTypography.body(17))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                .frame(width: 64, height: 44)
                .padding(.top, 8)
                .padding(.trailing, 12)
            }
            .environment(auth)
        }
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            if beat == .capture && quizIndex == nil {
                Color.clear.frame(width: 44, height: 44)
            } else {
                Button {
                    LexHaptics.tap()
                    goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                .disabled(isSaving)
            }

            Spacer(minLength: 8)

            Button("Skip") {
                LexHaptics.tap()
                skip()
            }
            .lexFont(LexTypography.body(17))
            .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
            .frame(minWidth: 44, minHeight: 44)
            .buttonStyle(.plain)
            .disabled(isSaving)
        }
        .padding(.horizontal, LexTheme.horizontalPadding)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var stepContent: some View {
        if let quizIndex, let quiz = preview?.quizzes[safe: quizIndex] {
            quizScreen(quiz)
        } else {
            switch beat {
            case .capture:
                capture
            case .reminder:
                reminderScreen
            }
        }
    }

    private var capture: some View {
        VStack(spacing: 22) {
            centeredCopy(
                title: "Paste a line.",
                body: "Then tap the word you want to keep."
            )
            phraseEditor
        }
    }

    private var phraseEditor: some View {
        TextField(OnboardingPreferences.fieldPlaceholder, text: $phrase, axis: .vertical)
            .lexFont(LexTypography.editorial(22))
            .lineLimit(2...5)
            .focused($phraseFocused)
    }

    private var reminderScreen: some View {
        VStack(alignment: .leading, spacing: 28) {
            WordPage(
                word: preview?.word ?? selectedWord,
                pronunciation: preview?.pronunciation ?? "",
                sentence: preview?.context ?? keptLine,
                definition: preview?.definition ?? "",
                aside: preview?.reminder.content,
                slipping: false
            )
            if preview == nil && !isSaving {
                RhythmChangeControl(frequency: $rhythm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func quizScreen(_ quiz: PreviewQuizDTO) -> some View {
        VStack(spacing: 22) {
            Text(quiz.question)
                .lexFont(LexTypography.editorial(26))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            ShuffledAnswerList(
                answers: quiz.answers,
                seed: "\(quiz.type)|\(quiz.question)",
                selectedAnswer: selectedAnswer,
                revealed: revealed,
                correctAnswer: quiz.correctAnswer
            ) { answer in
                LexHaptics.tap()
                selectedAnswer = answer
                withAnimation(LexTheme.gentleAnimation) { revealed = true }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        VStack(spacing: 4) {
            if beat == .capture && quizIndex == nil {
                PhraseWordPicker(sentence: phrase, selectedWord: selectedWord) { core in
                    LexHaptics.tap()
                    selectedWord = core
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if showsTryOne {
                Button("Try One") {
                    LexHaptics.tap()
                    selectedAnswer = nil
                    revealed = false
                    quizIndex = 0
                }
                .lexFont(LexTypography.body(17))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                .frame(maxWidth: .infinity, minHeight: 44)
                .buttonStyle(.plain)
            }
            LexPrimaryButton(
                title: primaryTitle,
                isLoading: isSaving,
                isEnabled: canContinue
            ) {
                LexHaptics.tap()
                phraseFocused = false
                advance()
            }
        }
        .padding(.horizontal, LexTheme.horizontalPadding)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .background {
            LexColors.background(for: colorScheme, contrast: contrast)
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    LinearGradient(
                        colors: [.clear, LexColors.background(for: colorScheme, contrast: contrast)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 28)
                    .offset(y: -28)
                    .allowsHitTesting(false)
                }
        }
    }

    private var showsTryOne: Bool {
        beat == .reminder && preview != nil && quizIndex == nil && quizCount > 0 && !isSaving
    }

    private var primaryTitle: String {
        if quizIndex != nil { return "Start" }
        if beat == .reminder {
            return preview == nil ? "Keep this word" : "Start"
        }
        return "Continue"
    }

    private var canContinue: Bool {
        if isSaving { return false }
        if beat == .capture && quizIndex == nil { return !selectedWord.isEmpty }
        if quizIndex != nil { return revealed }
        return true
    }

    private func centeredCopy(title: String, body: String) -> some View {
        VStack(spacing: 14) {
            Text(title)
                .lexFont(LexTypography.body(34))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                .multilineTextAlignment(.center)
                .lineSpacing(2)
            Text(body)
                .lexFont(LexTypography.body(17))
                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity)
    }

    private func goBack() {
        errorMessage = nil
        if let quizIndex {
            selectedAnswer = nil
            revealed = false
            if quizIndex == 0 {
                self.quizIndex = nil
                beat = .reminder
            } else {
                self.quizIndex = quizIndex - 1
            }
            return
        }
        guard beat == .reminder else { return }
        beat = .capture
    }

    private func skip() {
        let from = progressStage
        if from != "result" {
            OnboardingProgress.skip(from: from, to: "result", signedIn: auth.isSignedIn)
        }
        finish()
    }

    private func advance() {
        if quizIndex != nil {
            finish()
            return
        }
        switch beat {
        case .capture:
            if let preview,
               preview.word.compare(selectedWord, options: .caseInsensitive) != .orderedSame
                || preview.context != keptLine {
                self.preview = nil
            }
            beat = .reminder
        case .reminder:
            if preview == nil {
                keepWord()
            } else {
                finish()
            }
        }
    }

    private func keepWord() {
        guard !selectedWord.isEmpty else { return }
        OnboardingPreferences.rhythm = rhythm
        if auth.isSignedIn {
            Task { await runPreview() }
        } else {
            showSignIn = true
        }
    }

    private func runPreview() async {
        let word = selectedWord.savedForm
        guard !word.isEmpty else { return }
        if preview?.word.compare(word, options: .caseInsensitive) == .orderedSame {
            beat = .reminder
            quizIndex = nil
            return
        }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let result = try await LexAPI.previewWord(word: word, phrase: keptLine, frequency: rhythm)
            preview = result
            beat = .reminder
            quizIndex = nil
            LexHaptics.settle()
            await store.load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func finish() {
        OnboardingPreferences.rhythm = rhythm
        OnboardingPreferences.hasCompleted = true
        OnboardingPreferences.pending = nil
        store.selectedTab = .today
        onboarding.dismissedThisLaunch = true
        OnboardingProgress.complete(signedIn: auth.isSignedIn)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

#Preview {
    OnboardingFlowView()
        .environment(AuthSession())
        .environment(AppStore())
        .environment(OnboardingCoordinator())
}
