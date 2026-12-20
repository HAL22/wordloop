import SwiftUI

struct TodayView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(AppStore.self) private var store
    @Binding var showCapture: Bool
    @State private var selectedWord: WordItem?
    @State private var activeReminder: ReminderSession?
    @State private var activeQuiz: QuizSession?

    var body: some View {
        NavigationStack {
            ZStack {
                AtmosphericBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        if let message = store.errorMessage {
                            LexNotice(message: message) {
                                store.errorMessage = nil
                            }
                            .padding(.top, 16)
                        }
                        plate
                            .padding(.top, 28)
                    }
                    .padding(.horizontal, LexTheme.horizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 110)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lexReadableColumn()
                }
            }
            .lexScreenChrome()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    AccountMenu()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        LexHaptics.tap()
                        showCapture = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.medium))
                            .foregroundStyle(ink)
                            .frame(width: 42, height: 42)
                            .background(LexColors.quietFill(for: colorScheme, contrast: contrast), in: Circle())
                    }
                    .accessibilityLabel("Keep a word")
                }
            }
            .refreshable { await store.load() }
            .task(id: "\(store.pushSignal)-\(store.hasLoaded)") {
                guard store.hasLoaded, store.pushRequest != nil else { return }
                await Task.yield()
                openPushIfNeeded()
            }
            .onChange(of: activeReminder?.id) { old, new in
                if old != nil, new == nil {
                    PushRegistration.shared.setBadge(store.dueCount)
                }
            }
            .onChange(of: activeQuiz?.id) { old, new in
                if old != nil, new == nil {
                    PushRegistration.shared.setBadge(store.dueCount)
                }
            }
            .navigationDestination(item: $selectedWord) { word in
                WordDetailView(word: word)
            }
            .navigationDestination(item: $activeReminder) { session in
                ReminderExperienceView(kind: session.kind, word: session.word, reminder: session.reminder)
            }
            .navigationDestination(item: $activeQuiz) { session in
                QuizExperienceView(quiz: session.quiz, word: session.word)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                .lexFont(LexTypography.section(11))
                .tracking(1.1)
                .foregroundStyle(secondary)
            Text(MockData.greeting())
                .lexFont(LexTypography.pageTitle(32))
                .foregroundStyle(ink)
            Text(subtitle)
                .lexFont(LexTypography.body(16))
                .foregroundStyle(secondary)
        }
        .padding(.top, 8)
    }

    private var subtitle: String {
        if store.words.isEmpty {
            return "A quiet place for the words you want to keep."
        }
        return "A little time with the words you’re keeping."
    }

    private var reminders: [FeedItem] {
        store.feed.filter { $0.kind == .reminder }
    }

    private var quizzes: [FeedItem] {
        store.feed.filter { $0.kind == .quiz }
    }

    private var plate: some View {
        VStack(alignment: .leading, spacing: 28) {
            if !store.hasLoaded && store.words.isEmpty && store.feed.isEmpty {
                gathering
            } else if store.words.isEmpty {
                emptyCapture
            } else if !store.feed.isEmpty {
                practiceOverview
                if !reminders.isEmpty {
                    TodayStack(title: "Reminders", items: reminders, onOpen: open)
                }
                if !quizzes.isEmpty {
                    TodayStack(title: "Quizzes", items: quizzes, onOpen: open)
                }
            } else {
                caughtUp
            }
        }
    }

    private var practiceOverview: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("A GENTLE PRACTICE")
                        .lexFont(LexTypography.section(11))
                        .tracking(1.1)
                        .foregroundStyle(LexColors.action(for: colorScheme, contrast: contrast))
                    Text(store.dueCount == 1 ? "One moment with your words" : "\(store.dueCount) moments with your words")
                        .lexFont(LexTypography.headline(22))
                        .foregroundStyle(ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "leaf")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(LexColors.action(for: colorScheme, contrast: contrast))
                    .frame(width: 38, height: 38)
                    .background(LexColors.background(for: colorScheme, contrast: contrast).opacity(0.7), in: Circle())
                    .accessibilityHidden(true)
            }

            HStack(spacing: 16) {
                if !reminders.isEmpty {
                    practiceCount(reminders.count, singular: "reminder", plural: "reminders", symbol: "bell")
                }
                if !reminders.isEmpty && !quizzes.isEmpty {
                    Rectangle()
                        .fill(LexColors.action(for: colorScheme, contrast: contrast).opacity(0.22))
                        .frame(width: 1, height: 28)
                        .accessibilityHidden(true)
                }
                if !quizzes.isEmpty {
                    practiceCount(quizzes.count, singular: "quiz", plural: "quizzes", symbol: "sparkles")
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LexColors.actionSurface(for: colorScheme, contrast: contrast))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(LexColors.action(for: colorScheme, contrast: contrast).opacity(0.16), lineWidth: 1)
                }
        }
        .accessibilityElement(children: .combine)
    }

    private func practiceCount(_ count: Int, singular: String, plural: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .accessibilityHidden(true)
            Text("\(count) \(count == 1 ? singular : plural)")
                .lexFont(LexTypography.caption(13))
                .monospacedDigit()
        }
        .foregroundStyle(secondary)
        .accessibilityElement(children: .combine)
    }

    private var caughtUp: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "checkmark")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(LexColors.action(for: colorScheme, contrast: contrast))
                .frame(width: 40, height: 40)
                .background(LexColors.actionSurface(for: colorScheme, contrast: contrast), in: Circle())
                .accessibilityHidden(true)
            Text("All caught up")
                .lexFont(LexTypography.headline(26))
                .foregroundStyle(ink)
            Text("Your words can rest for a while. Come back when you’re ready.")
                .lexFont(LexTypography.body(16))
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                LexHaptics.tap()
                store.selectedTab = .library
            } label: {
                Label("Browse your words", systemImage: "arrow.right")
                    .lexFont(LexTypography.body(15, weight: .semibold))
                    .foregroundStyle(LexColors.action(for: colorScheme, contrast: contrast))
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }

    private var gathering: some View {
        LexStatusLine(
            title: "Gathering today’s words",
            message: "Lex is catching up with what you saved."
        )
    }

    private var emptyCapture: some View {
        Button {
            LexHaptics.tap()
            showCapture = true
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                Text("Start with a sentence")
                    .lexFont(LexTypography.editorial(34))
                    .foregroundStyle(ink)
                Text("Paste a line from a book, then tap the word you want to keep.")
                    .lexFont(LexTypography.body(17))
                    .foregroundStyle(secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(LexPressStyle())
    }

    private var ink: Color { LexColors.primaryText(for: colorScheme, contrast: contrast) }
    private var secondary: Color { LexColors.secondaryText(for: colorScheme, contrast: contrast) }

    private func openPushIfNeeded() {
        guard store.hasLoaded, let request = store.pushRequest else { return }
        store.pushRequest = nil
        if request.kind == .reminder,
           let session = store.dueReminders.first(where: { $0.reminder.id == request.itemId }) {
            activeReminder = session
            PushRegistration.shared.setBadge(max(store.dueCount - 1, 0))
            return
        }
        if request.kind == .quiz,
           let session = store.dueQuizzes.first(where: { $0.quiz.id == request.itemId }) {
            activeQuiz = session
            PushRegistration.shared.setBadge(max(store.dueCount - 1, 0))
            return
        }
        if let first = store.feed.first {
            open(first)
            PushRegistration.shared.setBadge(max(store.dueCount - 1, 0))
        }
    }

    private func open(_ item: FeedItem) {
        LexHaptics.soft()
        switch item.kind {
        case .reminder:
            if let word = item.word, let reminder = item.reminder {
                activeReminder = ReminderSession(word: word, reminder: reminder)
            }
        case .quiz:
            if let word = item.word, let quiz = item.quiz {
                activeQuiz = QuizSession(word: word, quiz: quiz)
            }
        case .progress:
            selectedWord = item.word
        }
    }
}

private struct TodayStack: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    let title: String
    let items: [FeedItem]
    let onOpen: (FeedItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .lexFont(LexTypography.body(19, weight: .semibold))
                    .foregroundStyle(ink)
                Spacer(minLength: 12)
                Text("\(items.count)")
                    .lexFont(LexTypography.caption(13))
                    .monospacedDigit()
                    .foregroundStyle(secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(LexColors.quietFill(for: colorScheme, contrast: contrast), in: Capsule())
            }
            .padding(.bottom, 8)
            .accessibilityElement(children: .combine)

            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                Button {
                    onOpen(item)
                } label: {
                    row(item)
                }
                .buttonStyle(LexPressStyle())
                .accessibilityLabel(spoken(item))
                .accessibilityHint(item.kind == .reminder ? "Opens this reminder" : "Opens this quiz")

                if index < items.count - 1 {
                    Rectangle()
                        .fill(LexColors.hairline(for: colorScheme, contrast: contrast))
                        .frame(height: 0.5)
                        .padding(.leading, 42)
                }
            }
        }
    }

    private func row(_ item: FeedItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.kind == .reminder ? "bell" : "sparkles")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(secondary)
                .frame(width: 30, height: 30)
                .background(LexColors.quietFill(for: colorScheme, contrast: contrast), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(rowTitle(item))
                    .lexFont(LexTypography.body(17, weight: .semibold))
                    .foregroundStyle(ink)
                    .lexLineLimit(2)
                Text(rowDetail(item))
                    .lexFont(LexTypography.body(14))
                    .foregroundStyle(secondary)
                    .lexLineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(secondary.opacity(0.7))
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private func rowTitle(_ item: FeedItem) -> String {
        if item.isMissingWord { return "A missing word" }
        return item.word?.word ?? item.title
    }

    private func rowDetail(_ item: FeedItem) -> String {
        if item.isMissingWord, !item.preview.isEmpty { return item.preview }
        return item.kind == .reminder ? "Reminder · Revisit this word" : "Quick quiz · Test your recall"
    }

    private func spoken(_ item: FeedItem) -> String {
        let kind = item.kind == .reminder ? "Reminder" : "Quiz"
        return "\(kind), \(rowTitle(item))"
    }

    private var ink: Color { LexColors.primaryText(for: colorScheme, contrast: contrast) }
    private var secondary: Color { LexColors.secondaryText(for: colorScheme, contrast: contrast) }
}

#Preview {
    let store = AppStore()
    store.hasLoaded = true
    return TodayView(showCapture: .constant(false))
        .environment(store)
        .environment(AuthSession())
}
