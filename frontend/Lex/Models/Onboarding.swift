import Foundation
import Observation

/// How often someone reads. Kept so an earlier answer can still be read back.
enum ReadingPace: String, CaseIterable, Identifiable {
    case sometimes
    case weekly
    case often
    case daily

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sometimes: "Now and then"
        case .weekly: "A few times a week"
        case .often: "Most days"
        case .daily: "Every day"
        }
    }

    var rhythm: ReminderFrequency {
        self == .sometimes ? .light : .balanced
    }

    static func stored(_ raw: String?) -> ReadingPace {
        switch raw {
        case "sometimes", "articles": .sometimes
        case "weekly", "monthly": .weekly
        case "often": .often
        case "daily", "constant": .daily
        default: .weekly
        }
    }
}

enum ReadingMedium: String, CaseIterable, Identifiable {
    case ebooks
    case physical
    case newspapers
    case articles

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ebooks: "Ebooks"
        case .physical: "Physical books"
        case .newspapers: "Newspapers"
        case .articles: "Articles"
        }
    }
}

enum OnboardingBeat: Int, CaseIterable, Identifiable {
    case capture
    case reminder

    var id: Int { rawValue }

    var stageName: String {
        switch self {
        case .capture: "capture"
        case .reminder: "reminder"
        }
    }
}

enum OnboardingPending: String {
    case keepWord
    case ownLine
}

/// First-run answers, and the testing switch read every time Lex opens.
enum OnboardingPreferences {
    static let replayKey = "lex.onboarding.replayOnLaunch"
    private static let completedKey = "lex.onboarding.completed"
    private static let paceKey = "lex.onboarding.pace"
    private static let rhythmKey = "lex.onboarding.rhythm"
    private static let mediaKey = "lex.onboarding.media"
    private static let pendingKey = "lex.onboarding.pending"
    private static let pendingWordKey = "lex.onboarding.pendingWord"
    private static let pendingPhraseKey = "lex.onboarding.pendingPhrase"

    /// Writes the testing default once, before any screen reads it.
    /// Debug builds start with the first run on every launch. Release builds do not.
    /// `LEX_REPLAY_ONBOARDING` is not stored here; it overrides the switch while set.
    static func bootstrap() {
        guard UserDefaults.standard.object(forKey: replayKey) == nil else { return }
        #if DEBUG
        UserDefaults.standard.set(true, forKey: replayKey)
        #else
        UserDefaults.standard.set(false, forKey: replayKey)
        #endif
    }

    static var replayLockedByEnvironment: Bool {
        environmentOverride != nil
    }

    /// When set in the scheme, this wins over the Account switch for that run.
    static var replayOnLaunch: Bool {
        if let environmentOverride { return environmentOverride }
        return UserDefaults.standard.bool(forKey: replayKey)
    }

    static var hasCompleted: Bool {
        get { UserDefaults.standard.bool(forKey: completedKey) }
        set { UserDefaults.standard.set(newValue, forKey: completedKey) }
    }

    static var pace: ReadingPace {
        get { ReadingPace.stored(UserDefaults.standard.string(forKey: paceKey)) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: paceKey) }
    }

    /// How often a kept word comes back. Balanced until someone changes it.
    static var rhythm: ReminderFrequency {
        get {
            if let raw = UserDefaults.standard.string(forKey: rhythmKey),
               let rhythm = ReminderFrequency(rawValue: raw) {
                return rhythm
            }
            return pace.rhythm
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: rhythmKey) }
    }

    static var media: [ReadingMedium] {
        get {
            guard let raw = UserDefaults.standard.array(forKey: mediaKey) as? [String] else { return [] }
            return raw.compactMap(ReadingMedium.init(rawValue:))
        }
        set { UserDefaults.standard.set(newValue.map(\.rawValue), forKey: mediaKey) }
    }

    static var pending: OnboardingPending? {
        get {
            guard let raw = UserDefaults.standard.string(forKey: pendingKey) else { return nil }
            return OnboardingPending(rawValue: raw)
        }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue.rawValue, forKey: pendingKey)
            } else {
                UserDefaults.standard.removeObject(forKey: pendingKey)
                UserDefaults.standard.removeObject(forKey: pendingWordKey)
                UserDefaults.standard.removeObject(forKey: pendingPhraseKey)
            }
        }
    }

    static var pendingWord: String {
        get { UserDefaults.standard.string(forKey: pendingWordKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: pendingWordKey) }
    }

    static var pendingPhrase: String? {
        get {
            let value = UserDefaults.standard.string(forKey: pendingPhraseKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        set {
            let trimmed = newValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if trimmed.isEmpty {
                UserDefaults.standard.removeObject(forKey: pendingPhraseKey)
            } else {
                UserDefaults.standard.set(trimmed, forKey: pendingPhraseKey)
            }
        }
    }

    static var captureInstruction: String {
        "Paste a line, then tap the word."
    }

    static var fieldPlaceholder: String {
        "She enjoyed the ephemeral beauty of the moment."
    }

    private static var environmentOverride: Bool? {
        guard let raw = ProcessInfo.processInfo.environment["LEX_REPLAY_ONBOARDING"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
              !raw.isEmpty
        else { return nil }
        return raw == "1" || raw == "true" || raw == "yes"
    }
}

@MainActor
@Observable
final class OnboardingCoordinator {
    /// Hides the flow for the rest of this launch after it is finished or dismissed.
    var dismissedThisLaunch = false

    var isShowing: Bool {
        guard !dismissedThisLaunch else { return false }
        return !OnboardingPreferences.hasCompleted
    }

    func fulfillIfNeeded(store: AppStore) async {
        guard !isShowing, let pending = OnboardingPreferences.pending else { return }
        let word = OnboardingPreferences.pendingWord
        let phrase = OnboardingPreferences.pendingPhrase
        OnboardingPreferences.pending = nil
        switch pending {
        case .keepWord:
            await keepPendingWord(word, phrase: phrase, store: store)
        case .ownLine:
            store.selectedTab = .today
            store.captureRequested = true
        }
    }

    func keepPendingWord(_ word: String, phrase: String?, store: AppStore) async {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !store.hasLoaded {
            await store.load()
        }
        let alreadyKept = store.words.contains {
            $0.word.compare(trimmed, options: .caseInsensitive) == .orderedSame
        }
        guard !alreadyKept else {
            store.selectedTab = .today
            return
        }
        do {
            _ = try await store.createWord(
                word: trimmed,
                phrase: phrase,
                frequency: OnboardingPreferences.rhythm
            )
        } catch {
            store.errorMessage = error.localizedDescription
        }
        store.selectedTab = .today
    }
}

/// Remembers the first-run position until Lex can store it on the account.
@MainActor
enum OnboardingProgress {
    static let order = ["capture", "reminder", "quiz", "result"]

    private struct Event: Codable, Equatable {
        var type: String
        var stage: String
        var quizIndex: Int?
    }

    private struct Log: Codable {
        var status = "in_progress"
        var currentStage = "capture"
        var currentQuizIndex: Int?
        var skippedStages: [String] = []
        var events: [Event] = []
    }

    private struct Body: Encodable {
        var currentStage: String
        var status: String
        var skippedStages: [String]
        var currentQuizIndex: Int?
        var events: [Event]
    }

    private struct Ack: Decodable {
        var status: String
    }

    private static let key = "lex.onboarding.progressLog"

    static func enter(_ stage: String, quizIndex: Int? = nil, signedIn: Bool) {
        guard order.contains(stage) else { return }
        var log = load()
        if log.status == "completed" {
            log.status = "in_progress"
            log.skippedStages = []
        }
        log.skippedStages.removeAll { $0 == stage }
        log.currentStage = stage
        log.currentQuizIndex = stage == "quiz" ? quizIndex : nil
        let event = Event(type: "entered", stage: stage, quizIndex: log.currentQuizIndex)
        if log.events.last != event {
            log.events.append(event)
        }
        store(log, signedIn: signedIn)
    }

    static func skip(from: String, to: String, signedIn: Bool) {
        guard
            let start = order.firstIndex(of: from),
            let end = order.firstIndex(of: to),
            start < end
        else { return }
        var log = load()
        if log.status == "completed" {
            log.status = "in_progress"
            log.skippedStages = []
        }
        for stage in order[start..<end] {
            if !log.skippedStages.contains(stage) {
                log.skippedStages.append(stage)
            }
            log.events.append(Event(type: "skipped", stage: stage, quizIndex: nil))
        }
        log.currentStage = to
        log.currentQuizIndex = nil
        store(log, signedIn: signedIn)
    }

    static func complete(signedIn: Bool) {
        var log = load()
        log.status = "completed"
        log.currentStage = "result"
        log.currentQuizIndex = nil
        log.events.append(Event(type: "completed", stage: "result", quizIndex: nil))
        store(log, signedIn: signedIn)
    }

    private static var flushing = false
    private static var flushAgain = false

    static func accountHasFinished() async -> Bool {
        struct Status: Decodable { var status: String }
        do {
            let status: Status = try await APIClient.get("/onboarding/progress")
            return status.status == "completed"
        } catch {
            return false
        }
    }

    static func flush(signedIn: Bool) async {
        guard signedIn else { return }
        if flushing {
            flushAgain = true
            return
        }
        flushing = true
        defer {
            flushing = false
            if flushAgain {
                flushAgain = false
                Task { await flush(signedIn: true) }
            }
        }
        let log = load()
        guard !log.events.isEmpty else { return }
        let body = Body(
            currentStage: log.currentStage,
            status: log.status,
            skippedStages: log.skippedStages,
            currentQuizIndex: log.currentQuizIndex,
            events: log.events
        )
        do {
            let _: Ack = try await APIClient.post("/onboarding/progress", body: body)
        } catch {
            return
        }
        var latest = load()
        if latest.events.starts(with: log.events) {
            latest.events.removeFirst(log.events.count)
            save(latest)
        }
    }

    private static func store(_ log: Log, signedIn: Bool) {
        save(log)
        guard signedIn else { return }
        Task { await flush(signedIn: true) }
    }

    private static func load() -> Log {
        guard
            let data = UserDefaults.standard.data(forKey: key),
            let log = try? JSONDecoder().decode(Log.self, from: data)
        else { return Log() }
        return log
    }

    private static func save(_ log: Log) {
        guard let data = try? JSONEncoder().encode(log) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
