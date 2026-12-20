import Foundation

struct WordPreviewDTO: Decodable {
    let id: String
    let word: String
    let definition: String?
    let pronunciation: String?
    let context: String?
    let reminder: PreviewReminderDTO
    let quizzes: [PreviewQuizDTO]
}

struct PreviewReminderDTO: Decodable {
    let type: String
    let content: String
}

struct PreviewQuizDTO: Decodable {
    let type: String
    let question: String
    let answers: [String]
    let correctAnswer: String
}

struct WordListDTO: Decodable {
    let words: [WordDTO]
    let total: Int

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        words = (try? c.decode([WordDTO].self, forKey: .words)) ?? []
        total = (try? c.decode(Int.self, forKey: .total)) ?? words.count
    }

    private enum CodingKeys: String, CodingKey {
        case words, total
    }
}

struct WordDTO: Decodable, Identifiable {
    let id: String
    let word: String
    let definition: String?
    let pronunciation: String?
    let exampleUsage: String?
    let exampleUsages: [String]?
    let emotionalAssociation: String?
    let state: String
    let memoryScore: Double
    let createdAt: Date?
    let lastReviewedAt: Date?
    let context: String?
    let frequency: String?
    let generationStatus: String?
    let learningAssetsStatus: String?
    let reminders: [ReminderDTO]?
    let quizzes: [QuizDTO]?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        word = try c.decode(String.self, forKey: .word)
        definition = try c.decodeIfPresent(String.self, forKey: .definition)
        pronunciation = try c.decodeIfPresent(String.self, forKey: .pronunciation)
        exampleUsage = try c.decodeIfPresent(String.self, forKey: .exampleUsage)
        exampleUsages = try c.decodeIfPresent([String].self, forKey: .exampleUsages)
        emotionalAssociation = try c.decodeIfPresent(String.self, forKey: .emotionalAssociation)
        state = (try c.decodeIfPresent(String.self, forKey: .state)) ?? "new"
        memoryScore = c.decodeLossyDouble(forKey: .memoryScore)
        createdAt = c.decodeLossyDate(forKey: .createdAt)
        lastReviewedAt = c.decodeLossyDate(forKey: .lastReviewedAt)
        context = try c.decodeIfPresent(String.self, forKey: .context)
        frequency = try c.decodeIfPresent(String.self, forKey: .frequency)
        generationStatus = try c.decodeIfPresent(String.self, forKey: .generationStatus)
        learningAssetsStatus = try c.decodeIfPresent(String.self, forKey: .learningAssetsStatus)
        reminders = try c.decodeIfPresent([ReminderDTO].self, forKey: .reminders)
        quizzes = try c.decodeIfPresent([QuizDTO].self, forKey: .quizzes)
    }

    private enum CodingKeys: String, CodingKey {
        case id, word, definition, pronunciation
        case exampleUsage, exampleUsages, emotionalAssociation
        case state, memoryScore, createdAt, lastReviewedAt
        case context, frequency, generationStatus, learningAssetsStatus
        case reminders, quizzes
    }
}

struct ReminderDTO: Decodable, Identifiable {
    let id: String
    let type: String
    let content: String
    let scheduledFor: Date?
    let delivered: Bool?
    let opened: Bool?
    let openedAt: Date?
    let wordId: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = (try c.decodeIfPresent(String.self, forKey: .type)) ?? "meaning"
        content = (try c.decodeIfPresent(String.self, forKey: .content)) ?? ""
        scheduledFor = c.decodeLossyDate(forKey: .scheduledFor)
        delivered = try c.decodeIfPresent(Bool.self, forKey: .delivered)
        opened = try c.decodeIfPresent(Bool.self, forKey: .opened)
        openedAt = c.decodeLossyDate(forKey: .openedAt)
        wordId = try c.decodeIfPresent(String.self, forKey: .wordId)
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, content, scheduledFor, delivered, opened, openedAt, wordId
    }
}

struct QuizDTO: Decodable, Identifiable {
    let id: String
    let type: String
    let question: String
    let answers: [String]
    let correctAnswer: String?
    let availableAt: Date?
    let completed: Bool?
    let unlocked: Bool?
    let wordId: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = (try c.decodeIfPresent(String.self, forKey: .type)) ?? "recognition"
        question = (try c.decodeIfPresent(String.self, forKey: .question)) ?? ""
        answers = (try c.decodeIfPresent([String].self, forKey: .answers)) ?? []
        correctAnswer = try c.decodeIfPresent(String.self, forKey: .correctAnswer)
        availableAt = c.decodeLossyDate(forKey: .availableAt)
        completed = try c.decodeIfPresent(Bool.self, forKey: .completed)
        unlocked = try c.decodeIfPresent(Bool.self, forKey: .unlocked)
        wordId = try c.decodeIfPresent(String.self, forKey: .wordId)
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, question, answers, correctAnswer, availableAt, completed, unlocked, wordId
    }
}

struct TodayReviewsDTO: Decodable {
    let date: Date?
    let items: [TodayReviewItemDTO]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = c.decodeLossyDate(forKey: .date)
        items = (try? c.decode([TodayReviewItemDTO].self, forKey: .items)) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case date, items
    }
}

struct TodayReviewItemDTO: Decodable {
    let word: WordDTO
    let reminders: [ReminderDTO]
    let quizzes: [QuizDTO]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        word = try c.decode(WordDTO.self, forKey: .word)
        reminders = (try c.decodeIfPresent([ReminderDTO].self, forKey: .reminders)) ?? []
        quizzes = (try c.decodeIfPresent([QuizDTO].self, forKey: .quizzes)) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case word, reminders, quizzes
    }
}

struct InsightWordDTO: Decodable, Identifiable {
    let id: String
    let word: String
}

struct InsightsDTO: Decodable {
    let totalWords: Int
    let wordsByState: [String: Int]
    let averageMemoryScore: Double
    let remindersOpenedWeek: Int
    let quizzesCompletedWeek: Int
    let fragileWords: [InsightWordDTO]
    let stableWords: Int

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalWords = (try? c.decode(Int.self, forKey: .totalWords)) ?? 0
        wordsByState = (try? c.decode([String: Int].self, forKey: .wordsByState)) ?? [:]
        averageMemoryScore = c.decodeLossyDouble(forKey: .averageMemoryScore)
        remindersOpenedWeek = (try? c.decode(Int.self, forKey: .remindersOpenedWeek)) ?? 0
        quizzesCompletedWeek = (try? c.decode(Int.self, forKey: .quizzesCompletedWeek)) ?? 0
        fragileWords = (try? c.decode([InsightWordDTO].self, forKey: .fragileWords)) ?? []
        stableWords = (try? c.decode(Int.self, forKey: .stableWords)) ?? 0
    }

    private enum CodingKeys: String, CodingKey {
        case totalWords, wordsByState, averageMemoryScore
        case remindersOpenedWeek, quizzesCompletedWeek, fragileWords, stableWords
    }
}

struct SubmitQuizDTO: Decodable {
    let correct: Bool
    let memoryScore: Double
    let wordState: String
    let correctAnswer: String
    let followUp: QuizDTO?
    let quizCount: Int?
    let quizLimit: Int?
}

struct EventDTO: Decodable {
    let id: String
    let type: String
}

struct SessionDTO: Decodable {
    let userId: String
    let email: String?
    let name: String?
}

extension KeyedDecodingContainer {
    func decodeLossyDate(forKey key: Key) -> Date? {
        guard contains(key) else { return nil }
        if (try? decodeNil(forKey: key)) == true { return nil }
        guard let raw = try? decode(String.self, forKey: key) else { return nil }
        return ISODate.parse(raw)
    }

    func decodeLossyDouble(forKey key: Key) -> Double {
        if let value = try? decode(Double.self, forKey: key) { return value }
        if let value = try? decode(Int.self, forKey: key) { return Double(value) }
        return 0
    }
}

enum ISODate {
    static func parse(_ raw: String) -> Date? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return nil }
        if value.hasSuffix("+00:00") {
            value = String(value.dropLast(6)) + "Z"
        } else if value.hasSuffix("+0000") {
            value = String(value.dropLast(5)) + "Z"
        }
        if !value.hasSuffix("Z"), value.count >= 19 {
            value += "Z"
        }

        if let date = makeFormatter(fractional: true).date(from: value) { return date }
        if let date = makeFormatter(fractional: false).date(from: value) { return date }

        if let dot = value.firstIndex(of: "."),
           let zone = value.lastIndex(of: "Z"),
           dot < zone {
            let fraction = value[value.index(after: dot)..<zone]
            let millis = fraction.prefix(3).padding(toLength: 3, withPad: "0", startingAt: 0)
            let withMillis = String(value[..<dot]) + "." + millis + "Z"
            if let date = makeFormatter(fractional: true).date(from: withMillis) { return date }
            let withoutFraction = String(value[..<dot]) + "Z"
            if let date = makeFormatter(fractional: false).date(from: withoutFraction) { return date }
        }
        return nil
    }

    private static func makeFormatter(fractional: Bool) -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = fractional
            ? [.withInternetDateTime, .withFractionalSeconds]
            : [.withInternetDateTime]
        return formatter
    }
}
