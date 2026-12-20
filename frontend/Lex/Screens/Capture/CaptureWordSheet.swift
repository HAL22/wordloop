import SwiftUI
import UIKit

struct CaptureWordSheet: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store

    @State private var phrase = ""
    @State private var selectedWord = ""
    @State private var frequency: ReminderFrequency = .balanced
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var createdWord: WordItem?
    @State private var appliedReadingPace = false
    @FocusState private var phraseFocused: Bool

    var initialPhrase: String = ""
    var onCreated: (WordItem) -> Void = { _ in }

    private var tokens: [PhraseToken] {
        PhraseToken.tokenize(phrase)
    }

    private var canSave: Bool {
        !selectedWord.isEmpty && !isSaving
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AtmosphericBackground()
                ScrollView(showsIndicators: false) {
                    Group {
                        if let createdWord {
                            firstMeeting(createdWord)
                        } else {
                            captureForm
                        }
                    }
                    .padding(.horizontal, LexTheme.horizontalPadding)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                    .lexReadableColumn()
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                footer
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { finish() }
                        .disabled(isSaving)
                }
            }
        }
        .interactiveDismissDisabled(isSaving || createdWord != nil)
        .onAppear {
            if !appliedReadingPace {
                frequency = OnboardingPreferences.rhythm
                appliedReadingPace = true
            }
            applySharedPhrase(initialPhrase)
            if phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                phraseFocused = true
            }
        }
        .onChange(of: initialPhrase) { _, newValue in
            applySharedPhrase(newValue)
        }
        .onChange(of: phrase) { _, newValue in
            autoSelectIfSingleWord(newValue)
        }
    }

    private var captureForm: some View {
        VStack(alignment: .leading, spacing: 28) {
            header
            phraseEditor
            RhythmChangeControl(frequency: $frequency)
        }
    }

    private func firstMeeting(_ word: WordItem) -> some View {
        WordPage(
            word: word.word,
            pronunciation: word.pronunciation,
            sentence: word.context,
            definition: word.definition,
            pending: word.definition.isEmpty
                ? "Lex is sitting with this word. The meaning will appear in a moment."
                : nil,
            slipping: word.state == .fragile || word.state == .recovery
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keep a word")
                .lexFont(LexTypography.body(32))
                .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
            Text(OnboardingPreferences.captureInstruction)
                .lexFont(LexTypography.body(16))
                .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
        }
    }

    private var phraseEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Spacer()
                if phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("Paste") {
                        guard let string = UIPasteboard.general.string else { return }
                        LexHaptics.tap()
                        phrase = string.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    .lexFont(LexTypography.body(16))
                    .foregroundStyle(LexColors.primaryText(for: colorScheme, contrast: contrast))
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
                }
            }
            TextField(OnboardingPreferences.fieldPlaceholder, text: $phrase, axis: .vertical)
                .lexFont(LexTypography.editorial(22))
                .lineLimit(2...6)
                .focused($phraseFocused)
                .textInputAutocapitalization(.sentences)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if createdWord == nil, tokens.count > 1 {
                PhraseWordPicker(sentence: phrase, selectedWord: selectedWord) { core in
                    LexHaptics.tap()
                    selectedWord = core
                }
            }
            if let errorMessage {
                Text(errorMessage)
                    .lexFont(LexTypography.caption(14))
                    .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if createdWord != nil || tokens.count < 2 {
                Text(createdWord == nil ? footerHint : "Lex will bring this back.")
                    .lexFont(createdWord == nil && selectedWord.isEmpty ? LexTypography.caption(14) : LexTypography.body(16))
                    .foregroundStyle(
                        createdWord != nil || !selectedWord.isEmpty
                            ? LexColors.primaryText(for: colorScheme, contrast: contrast)
                            : LexColors.secondaryText(for: colorScheme, contrast: contrast)
                    )
            }
            LexPrimaryButton(
                title: footerTitle,
                isLoading: isSaving,
                isEnabled: createdWord != nil || canSave
            ) {
                if createdWord != nil {
                    finish()
                } else {
                    phraseFocused = false
                    Task { await save() }
                }
            }
        }
        .padding(.horizontal, LexTheme.horizontalPadding)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background {
            LexColors.background(for: colorScheme, contrast: contrast)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var footerTitle: String {
        if createdWord != nil { return "Continue" }
        if isSaving { return "Remembering This…" }
        return "Help Me Remember This"
    }

    private var footerHint: String {
        if !selectedWord.isEmpty {
            return "Keeping “\(selectedWord)”"
        }
        if tokens.isEmpty {
            return "Paste or type a line from what you’re reading."
        }
        return "Tap the word you want to keep."
    }

    private func applySharedPhrase(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != phrase else { return }
        phrase = trimmed
        autoSelectIfSingleWord(trimmed)
        phraseFocused = false
    }

    private func autoSelectIfSingleWord(_ text: String) {
        let parts = PhraseToken.tokenize(text)
        if parts.count == 1 {
            selectedWord = parts[0].core.savedForm
        } else if !parts.contains(where: { $0.core.caseInsensitiveCompare(selectedWord) == .orderedSame }) {
            selectedWord = ""
        }
    }

    private func save() async {
        let word = selectedWord.savedForm
        guard !word.isEmpty else { return }
        isSaving = true
        errorMessage = nil
        let trimmedPhrase = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        let context = trimmedPhrase.localizedCaseInsensitiveContains(word) && trimmedPhrase != word
            ? trimmedPhrase
            : nil
        do {
            let created = try await store.createWord(
                word: word,
                phrase: context,
                frequency: frequency
            )
            withAnimation(LexTheme.gentleAnimation) {
                createdWord = created
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isSaving = false
    }

    private func finish() {
        if let createdWord {
            onCreated(createdWord)
        }
        dismiss()
    }
}
