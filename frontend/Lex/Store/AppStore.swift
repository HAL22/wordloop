import Foundation
import Observation

@Observable
final class AppStore {
    var words: [WordItem] = []
    var todayItems: [TodayReviewItemDTO] = []
    var insights: InsightsDTO?
    var isLoading = false
    var hasLoaded = false
    var isSaving = false
    var errorMessage: String?
    var selectedTab: LexTab = .today
    /// Set before the main tabs appear so the capture sheet opens for a line of their own.
    var captureRequested = false
    /// Passage handed over from the share extension. Kept until the capture sheet is shown.
    var pendingCapturePhrase: String?
    /// Bumps on each share so a second share still opens while a capture is already requested.
    var captureSignal = 0
    /// Set when a notification is tapped. Today opens this reminder or quiz.
    var pushRequest: PushRequest?
    var pushSignal = 0
    private var cacheUserId: String?
    private var lastLoadAt: Date?
    private var loadGeneration = 0

    var featuredWord: WordItem? {
        companionWord
    }

    var companionWord: WordItem? {
        guard feed.isEmpty else { return nil }
        return words.first { $0.state == .stable }
            ?? words.max { ($0.lastReviewedAt ?? .distantPast) < ($1.lastReviewedAt ?? .distantPast) }
            ?? words.first
    }

    var dueCount: Int { feed.count }

    var returnItems: [FeedItem] {
        feed.filter { $0.kind == .reminder }
    }

    var recallItems: [FeedItem] {
        feed.filter { $0.kind == .quiz }
    }

    var feed: [FeedItem] {
        var reminders: [FeedItem] = []
        var meaning: [FeedItem] = []
        var missing: [FeedItem] = []
        for entry in todayItems {
            let word = WordItem(dto: entry.word)
            if let reminder = entry.reminders.first {
                let sentence = word.context?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let preview = sentence.isEmpty ? reminder.content : sentence
                reminders.append(
                    FeedItem(
                        id: "reminder-\(reminder.id)",
                        kind: .reminder,
                        title: word.word,
                        subtitle: "Return",
                        preview: preview,
                        word: word,
                        reminder: ReminderItem(dto: reminder, wordId: word.id),
                        quiz: nil
                    )
                )
            }
            if let quiz = entry.quizzes.first {
                let missingWord = isMissingWordQuiz(quiz.type)
                let item = FeedItem(
                    id: "quiz-\(quiz.id)",
                    kind: .quiz,
                    title: missingWord ? "Missing word" : word.word,
                    subtitle: missingWord ? "Missing word" : "Recall",
                    preview: quiz.question,
                    word: word,
                    reminder: nil,
                    quiz: QuizItem(dto: quiz, wordId: word.id)
                )
                if missingWord {
                    missing.append(item)
                } else {
                    meaning.append(item)
                }
            }
        }
        return reminders + meaning + missing
    }

    var dueQuizzes: [QuizSession] {
        todayItems.flatMap { entry in
            let word = WordItem(dto: entry.word)
            return entry.quizzes.map { quiz in
                QuizSession(word: word, quiz: QuizItem(dto: quiz, wordId: word.id))
            }
        }
    }

    var dueReminders: [ReminderSession] {
        todayItems.flatMap { entry in
            let word = WordItem(dto: entry.word)
            return entry.reminders.map { reminder in
                ReminderSession(word: word, reminder: ReminderItem(dto: reminder, wordId: word.id))
            }
        }
    }

    func reset() {
        words = []
        todayItems = []
        insights = nil
        isLoading = false
        hasLoaded = false
        isSaving = false
        errorMessage = nil
        selectedTab = .today
        captureRequested = false
        pushRequest = nil
        pushSignal = 0
        if let cacheUserId {
            ShelfCache.clear(userId: cacheUserId)
        }
        cacheUserId = nil
        lastLoadAt = nil
        PushRegistration.shared.setBadge(0)
    }

    /// Shows the last saved reminders and quizzes before the network answers.
    func restoreShelf(userId: String) {
        cacheUserId = userId
        guard let cached = ShelfCache.load(userId: userId) else { return }
        words = cached.words.map(WordItem.init(dto:))
        todayItems = cached.today
        hasLoaded = true
        PushRegistration.shared.setBadge(dueCount)
    }

    /// A refresh that skips a load already running, or one that just finished.
    func refreshIfStale() async {
        if isLoading { return }
        if let lastLoadAt, Date().timeIntervalSince(lastLoadAt) < 2 { return }
        await load()
    }

    func notePush(_ userInfo: [AnyHashable: Any]) {
        guard let request = PushRequest(userInfo: userInfo) else {
            selectedTab = .today
            return
        }
        pushRequest = request
        pushSignal += 1
        selectedTab = .today
        Task { await refreshIfStale() }
    }

    /// `wordloop://` returns to Today. `wordloop://capture` also opens capture with shared text.
    func acceptSharedCapture(_ url: URL) {
        selectedTab = .today
        guard SharedCapture.isCaptureURL(url) else {
            LexLog.log("app ignored wordloop url host=\(url.host ?? "nil") path=\(url.path)")
            return
        }
        if let phrase = SharedCapture.phrase(from: url) {
            pendingCapturePhrase = phrase
            LexLog.log("app accepted capture, \(phrase.count) chars, signal will be \(captureSignal + 1)")
        } else {
            LexLog.log("app accepted capture with no phrase, signal will be \(captureSignal + 1)")
        }
        captureRequested = true
        captureSignal += 1
    }

    func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        isLoading = true
        defer {
            if generation == loadGeneration {
                isLoading = false
                hasLoaded = true
            }
        }
        do {
            async let wordsData = LexAPI.listWordsData()
            async let todayData = LexAPI.todayReviewsData()
            async let insightsTask = LexAPI.insights()
            let wordsPayload = try await wordsData
            let todayPayload = try await todayData
            let insightData = try? await insightsTask
            let wordList = try APIClient.decode(WordListDTO.self, from: wordsPayload)
            let today = try APIClient.decode(TodayReviewsDTO.self, from: todayPayload)
            guard generation == loadGeneration else { return }
            words = wordList.words.map(WordItem.init(dto:))
            todayItems = today.items
            if let insightData {
                insights = insightData
            }
            errorMessage = nil
            lastLoadAt = Date()
            if let cacheUserId {
                ShelfCache.save(userId: cacheUserId, words: wordsPayload, today: todayPayload)
            }
            PushRegistration.shared.setBadge(dueCount)
        } catch {
            guard generation == loadGeneration else { return }
            if words.isEmpty && todayItems.isEmpty {
                errorMessage = error.localizedDescription
            }
        }
    }

    func createWord(word: String, phrase: String?, frequency: ReminderFrequency) async throws -> WordItem {
        isSaving = true
        defer { isSaving = false }
        let created = try await LexAPI.createWord(word: word, phrase: phrase, frequency: frequency)
        let item = WordItem(dto: created)
        if let index = words.firstIndex(where: { $0.id == item.id }) {
            words[index] = item
        } else {
            words.insert(item, at: 0)
        }
        errorMessage = nil
        Task { await refreshUntilReady(item.id) }
        return item
    }

    func presentCapturedWord(_ word: WordItem) {
        if let index = words.firstIndex(where: { $0.id == word.id }) {
            words[index] = word
        } else {
            words.insert(word, at: 0)
        }
        selectedTab = .today
        Task { await load() }
    }

    private func refreshUntilReady(_ wordId: String) async {
        for _ in 0..<20 {
            await load()
            if let word = word(id: wordId), word.learningAssetsStatus != "pending" {
                return
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
    }

    @discardableResult
    func openReminder(_ reminder: ReminderItem) async -> Bool {
        do {
            try await LexAPI.recordEvent(
                type: "reminder_opened",
                wordId: reminder.wordId,
                reminderId: reminder.id
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func submitQuiz(
        _ quiz: QuizItem,
        answer: String,
        responseTime: Double
    ) async throws -> SubmitQuizDTO {
        let result = try await LexAPI.submitQuiz(
            quizId: quiz.id,
            wordId: quiz.wordId,
            answer: answer,
            responseTime: responseTime,
            confidence: 0.7
        )
        await load()
        return result
    }

    func word(id: String) -> WordItem? {
        words.first { $0.id == id }
    }

    func unlockedQuizzes(for wordId: String) -> [QuizItem] {
        todayItems
            .filter { $0.word.id == wordId }
            .flatMap { $0.quizzes.map { QuizItem(dto: $0, wordId: wordId) } }
    }

}

struct PushRequest: Equatable {
    enum Kind: Equatable {
        case reminder
        case quiz
    }

    var kind: Kind
    var itemId: String

    init?(userInfo: [AnyHashable: Any]) {
        let type = (userInfo["type"] as? String)?.lowercased() ?? ""
        if let reminderId = userInfo["reminderId"] as? String, !reminderId.isEmpty,
           type != "quiz" {
            kind = .reminder
            itemId = reminderId
            return
        }
        if let quizId = userInfo["quizId"] as? String, !quizId.isEmpty {
            kind = .quiz
            itemId = quizId
            return
        }
        return nil
    }
}

enum ShelfCache {
    private static func directory(userId: String) -> URL? {
        let safe = userId.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        guard !safe.isEmpty,
              let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return base.appendingPathComponent("lex-shelf", isDirectory: true).appendingPathComponent(safe, isDirectory: true)
    }

    static func load(userId: String) -> (words: [WordDTO], today: [TodayReviewItemDTO])? {
        guard let directory = directory(userId: userId) else { return nil }
        let wordsData = try? Data(contentsOf: directory.appendingPathComponent("words.json"))
        let todayData = try? Data(contentsOf: directory.appendingPathComponent("today.json"))
        guard let wordsData, let todayData else { return nil }
        guard let wordList = try? APIClient.decode(WordListDTO.self, from: wordsData),
              let today = try? APIClient.decode(TodayReviewsDTO.self, from: todayData)
        else { return nil }
        return (wordList.words, today.items)
    }

    static func save(userId: String, words: Data, today: Data) {
        guard let directory = directory(userId: userId) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? words.write(to: directory.appendingPathComponent("words.json"), options: .atomic)
        try? today.write(to: directory.appendingPathComponent("today.json"), options: .atomic)
    }

    static func clear(userId: String) {
        guard let directory = directory(userId: userId) else { return }
        try? FileManager.default.removeItem(at: directory)
    }
}
