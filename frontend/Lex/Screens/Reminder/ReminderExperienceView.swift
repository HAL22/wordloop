import SwiftUI

struct ReminderExperienceView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    let kind: ReminderKind
    let word: WordItem
    var reminder: ReminderItem?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showWord = false
    @State private var seenStarted = false
    @State private var seenRecorded = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                reminderBackground
                VStack(spacing: 0) {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            Spacer(minLength: 12)
                            VStack(alignment: .leading, spacing: 20) {
                                Text("A MOMENT WITH THIS WORD")
                                    .lexFont(LexTypography.section(11))
                                    .tracking(1.1)
                                    .foregroundStyle(LexColors.secondaryText(for: colorScheme, contrast: contrast))
                                WordPage(
                                    word: word.word,
                                    pronunciation: word.pronunciation,
                                    sentence: originalSentence,
                                    definition: definitionText,
                                    aside: extraCue,
                                    slipping: word.state == .fragile || word.state == .recovery
                                )
                            }
                            .opacity(showWord ? 1 : 0)
                            .padding(.horizontal, LexTheme.horizontalPadding)
                            .frame(maxWidth: 680)
                            Spacer(minLength: 12)
                        }
                        .frame(maxWidth: .infinity, minHeight: max(proxy.size.height - 108, 0))
                    }
                    .scrollBounceBehavior(.basedOnSize)

                    LexPrimaryButton(title: "Done for now") {
                        Task { await continueAfterReminder() }
                    }
                    .padding(.horizontal, LexTheme.horizontalPadding)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationBarBackButtonHidden(false)
        .onAppear(perform: reveal)
    }

    private func reveal() {
        guard !showWord else { return }
        Task { await markSeen() }
        if reduceMotion {
            showWord = true
            return
        }
        LexHaptics.settle()
        withAnimation(.easeInOut(duration: 0.7)) {
            showWord = true
        }
    }

    private func markSeen() async {
        guard !seenStarted, let reminder else { return }
        seenStarted = true
        if await store.openReminder(reminder) {
            seenRecorded = true
        } else {
            seenStarted = false
        }
    }

    private func continueAfterReminder() async {
        LexHaptics.soft()
        if !seenRecorded {
            await markSeen()
        }
        dismiss()
    }

    private var originalSentence: String? {
        let context = word.context?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return context.isEmpty ? nil : context
    }

    private var definitionText: String {
        let definition = word.definition.trimmingCharacters(in: .whitespacesAndNewlines)
        if !definition.isEmpty { return definition }
        return word.simplifiedMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var extraCue: String? {
        let body = (reminder?.content ?? fallbackContent).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return nil }
        if let originalSentence, body.caseInsensitiveCompare(originalSentence) == .orderedSame {
            return nil
        }
        if !definitionText.isEmpty, body.caseInsensitiveCompare(definitionText) == .orderedSame {
            return nil
        }
        return body
    }

    private var fallbackContent: String {
        switch kind {
        case .usage, .contextual: word.context ?? word.exampleUsage
        case .pronunciation: word.pronunciation
        case .meaning: word.simplifiedMeaning
        case .emotional: word.emotionalAssociation
        case .imagery, .contrast, .recovery: word.memoryInsight
        }
    }

    private var reminderBackground: some View {
        LexColors.background(for: colorScheme, contrast: contrast).ignoresSafeArea()
    }
}

#Preview {
    NavigationStack {
        ReminderExperienceView(kind: .usage, word: MockData.featuredWord)
            .environment(AppStore())
    }
}
