import Foundation

enum ReminderFrequency: String, CaseIterable, Identifiable, Codable {
    case light
    case balanced
    case intensive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: "Gentle"
        case .balanced: "Balanced"
        case .intensive: "Intensive"
        }
    }

    var subtitle: String {
        switch self {
        case .light: "Tomorrow, then a long pause"
        case .balanced: "Tomorrow, then a few days apart"
        case .intensive: "Tomorrow, then sooner"
        }
    }
}

enum WordFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case new = "New"
    case forming = "Forming"
    case slipping = "Slipping"
    case settled = "Settled"

    var id: String { rawValue }

    func includes(_ state: WordState) -> Bool {
        switch self {
        case .all:
            true
        case .new:
            state == .new
        case .forming:
            state == .reinforcing || state == .validating
        case .slipping:
            state == .fragile || state == .recovery
        case .settled:
            state == .stable
        }
    }
}

enum WordState: String {
    case new
    case reinforcing
    case validating
    case stable
    case fragile
    case recovery
}

enum MasteryLevel: String {
    case emerging
    case growing
    case strong
    case mastered

    var label: String {
        switch self {
        case .emerging: "Emerging"
        case .growing: "Growing"
        case .strong: "Strong"
        case .mastered: "Mastered"
        }
    }

    static func from(state: WordState, score: Double) -> MasteryLevel {
        switch state {
        case .new, .recovery, .fragile:
            .emerging
        case .reinforcing:
            .growing
        case .validating:
            score >= 0.8 ? .strong : .growing
        case .stable:
            .mastered
        }
    }
}

enum LexTab: Hashable {
    case today
    case library
    case insights
}

enum FeedItemKind {
    case reminder
    case quiz
    case progress
}

struct ReminderSession: Identifiable, Hashable {
    let word: WordItem
    let reminder: ReminderItem

    var id: String { reminder.id }
    var kind: ReminderKind { ReminderKind(apiValue: reminder.type) }
}

struct QuizSession: Identifiable, Hashable {
    let word: WordItem
    let quiz: QuizItem

    var id: String { quiz.id }
}

struct WordItem: Identifiable, Hashable {
    let id: String
    let word: String
    let pronunciation: String
    let definition: String
    let simplifiedMeaning: String
    let exampleUsage: String
    let exampleUsages: [String]
    let emotionalAssociation: String
    let context: String?
    let state: WordState
    let memoryScore: Double
    let frequency: String?
    let createdAt: Date?
    let lastReviewedAt: Date?
    let generationStatus: String
    let learningAssetsStatus: String
    let isFavorite: Bool

    var mastery: MasteryLevel {
        MasteryLevel.from(state: state, score: memoryScore)
    }

    var retentionConfidence: Double { memoryScore }
    var retentionPercent: Int { Int(memoryScore * 100) }
    var discoveredAt: Date { createdAt ?? Date() }

    var lastReviewed: String {
        guard let lastReviewedAt else { return "Not yet" }
        return lastReviewedAt.formatted(.relative(presentation: .named))
    }

    var savedAgo: String? {
        guard let createdAt else { return nil }
        return createdAt.formatted(.relative(presentation: .named))
    }

    var rhythmLabel: String? {
        guard let frequency, let rhythm = ReminderFrequency(rawValue: frequency) else { return nil }
        return rhythm.title
    }

    var memoryInsight: String {
        switch state {
        case .new:
            "This one is just arriving. A quiet reminder will follow."
        case .reinforcing:
            "You’re building a path back to this word."
        case .validating:
            "Recall is forming. Keep meeting it in passing."
        case .stable:
            "This word has settled in."
        case .fragile:
            "This one is slipping. A gentler cue will help."
        case .recovery:
            "Lex is bringing this back with a softer pass."
        }
    }

    /// Why a resting word is on Today when nothing is due.
    var restingEyebrow: String {
        switch state {
        case .stable:
            return "Settled"
        case .fragile, .recovery:
            return "Still with you"
        default:
            break
        }
        guard let createdAt else { return "From your reading" }
        let calendar = Calendar.current
        if calendar.isDateInToday(createdAt) { return "Kept today" }
        if calendar.isDateInYesterday(createdAt) { return "From yesterday" }
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: Date()) ?? .distantPast
        if createdAt >= weekAgo { return "From this week" }
        if let savedAgo { return "Kept \(savedAgo)" }
        return "From your reading"
    }

    var needsAttention: Bool {
        switch state {
        case .new, .fragile, .recovery: true
        case .reinforcing, .validating, .stable: false
        }
    }

    init(
        id: String,
        word: String,
        pronunciation: String,
        definition: String,
        simplifiedMeaning: String,
        exampleUsage: String,
        exampleUsages: [String] = [],
        emotionalAssociation: String,
        context: String? = nil,
        state: WordState = .new,
        memoryScore: Double = 0,
        frequency: String? = nil,
        createdAt: Date? = nil,
        lastReviewedAt: Date? = nil,
        generationStatus: String = "core_ready",
        learningAssetsStatus: String = "pending",
        isFavorite: Bool = false
    ) {
        self.id = id
        self.word = word
        self.pronunciation = pronunciation
        self.definition = definition
        self.simplifiedMeaning = simplifiedMeaning
        self.exampleUsage = exampleUsage
        self.exampleUsages = exampleUsages
        self.emotionalAssociation = emotionalAssociation
        self.context = context
        self.state = state
        self.memoryScore = memoryScore
        self.frequency = frequency
        self.createdAt = createdAt
        self.lastReviewedAt = lastReviewedAt
        self.generationStatus = generationStatus
        self.learningAssetsStatus = learningAssetsStatus
        self.isFavorite = isFavorite
    }

    init(dto: WordDTO) {
        let usages = dto.exampleUsages ?? (dto.exampleUsage.map { [$0] } ?? [])
        let definition = dto.definition ?? ""
        self.init(
            id: dto.id,
            word: dto.word,
            pronunciation: dto.pronunciation ?? "",
            definition: definition,
            simplifiedMeaning: definition,
            exampleUsage: dto.context ?? usages.first ?? dto.exampleUsage ?? "",
            exampleUsages: usages,
            emotionalAssociation: dto.emotionalAssociation ?? "",
            context: dto.context,
            state: WordState(rawValue: dto.state) ?? .new,
            memoryScore: dto.memoryScore,
            frequency: dto.frequency,
            createdAt: dto.createdAt,
            lastReviewedAt: dto.lastReviewedAt,
            generationStatus: dto.generationStatus ?? "pending",
            learningAssetsStatus: dto.learningAssetsStatus ?? "pending"
        )
    }
}

struct ReminderItem: Identifiable, Hashable {
    let id: String
    let wordId: String
    let type: String
    let content: String
    let scheduledFor: Date?
    let opened: Bool

    init(dto: ReminderDTO, wordId: String) {
        self.id = dto.id
        self.wordId = dto.wordId ?? wordId
        self.type = dto.type
        self.content = dto.content
        self.scheduledFor = dto.scheduledFor
        self.opened = dto.opened ?? false
    }
}

struct QuizItem: Identifiable, Hashable {
    let id: String
    let wordId: String
    let type: String
    let question: String
    let answers: [String]
    let correctAnswer: String?
    let unlocked: Bool
    let completed: Bool

    init(dto: QuizDTO, wordId: String) {
        self.id = dto.id
        self.wordId = dto.wordId ?? wordId
        self.type = dto.type
        self.question = dto.question
        self.answers = dto.answers
        self.correctAnswer = dto.correctAnswer
        self.unlocked = dto.unlocked ?? false
        self.completed = dto.completed ?? false
    }
}

struct MiniStat: Identifiable {
    let id: String
    let title: String
    let value: String

    init(title: String, value: String) {
        self.id = title
        self.title = title
        self.value = value
    }
}

struct FeedItem: Identifiable, Hashable {
    let id: String
    let kind: FeedItemKind
    let title: String
    let subtitle: String
    let preview: String
    var word: WordItem?
    var reminder: ReminderItem?
    var quiz: QuizItem?

    var isMissingWord: Bool {
        isMissingWordQuiz(quiz?.type ?? "")
    }

    var actionTitle: String {
        if isMissingWord { return "Missing word" }
        switch kind {
        case .reminder: return "Return"
        case .quiz: return "Recall"
        case .progress: return "Kept"
        }
    }
}

enum ReminderKind: String, CaseIterable {
    case usage
    case pronunciation
    case meaning
    case emotional
    case imagery
    case contrast
    case contextual
    case recovery

    var label: String {
        switch self {
        case .usage, .contextual: "From your reading"
        case .pronunciation: "How it sounds"
        case .meaning: "Meaning"
        case .emotional: "How it felt"
        case .imagery: "A picture of it"
        case .contrast: "Not its cousin"
        case .recovery: "A gentler look"
        }
    }

    init(apiValue: String) {
        self = ReminderKind(rawValue: apiValue) ?? .meaning
    }
}

enum QuizType: String, CaseIterable {
    case definition
    case synonym
    case antonym
    case situation
    case recognition
    case contextual
    case activeRecall = "active_recall"
    case recovery
}

func isMissingWordQuiz(_ type: String) -> Bool {
    type == QuizType.contextual.rawValue || type == QuizType.activeRecall.rawValue
}

struct QuizQuestion: Identifiable, Hashable {
    let id: String
    let type: QuizType
    let prompt: String
    let options: [String]
    let correctIndex: Int

    init(id: String = UUID().uuidString, type: QuizType, prompt: String, options: [String], correctIndex: Int) {
        self.id = id
        self.type = type
        self.prompt = prompt
        self.options = options
        self.correctIndex = correctIndex
    }
}

struct InsightMetric: Identifiable {
    let id: String
    let title: String
    let value: String
    let trend: String

    init(title: String, value: String, trend: String) {
        self.id = title
        self.title = title
        self.value = value
        self.trend = trend
    }
}

struct RetentionPoint: Identifiable {
    let id: String
    let label: String
    let value: Double

    init(label: String, value: Double) {
        self.id = label
        self.label = label
        self.value = value
    }
}
