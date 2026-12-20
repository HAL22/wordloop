import Foundation

enum LexAPI {
    static func listWords() async throws -> WordListDTO {
        try await APIClient.get("/words")
    }

    static func listWordsData() async throws -> Data {
        try await APIClient.getData("/words")
    }

    static func getWord(_ id: String) async throws -> WordDTO {
        try await APIClient.get("/words/\(id)")
    }

    static func previewWord(word: String, phrase: String?, frequency: ReminderFrequency) async throws -> WordPreviewDTO {
        try await APIClient.post(
            "/words/preview",
            body: CreateWordBody(
                word: word.savedForm,
                frequency: frequency.rawValue,
                context: phrase,
                phrase: phrase
            ),
            timeout: 120
        )
    }

    static func createWord(word: String, phrase: String?, frequency: ReminderFrequency) async throws -> WordDTO {
        try await APIClient.post(
            "/words",
            body: CreateWordBody(
                word: word.savedForm,
                frequency: frequency.rawValue,
                context: phrase,
                phrase: phrase
            )
        )
    }

    static func todayReviews() async throws -> TodayReviewsDTO {
        try await APIClient.get("/reviews/today")
    }

    static func todayReviewsData() async throws -> Data {
        try await APIClient.getData("/reviews/today")
    }

    static func insights() async throws -> InsightsDTO {
        try await APIClient.get("/insights")
    }

    static func registerDevice(token: String, timezone: String) async throws {
        try await APIClient.post(
            "/auth/device",
            body: DeviceTokenBody(token: token, timezone: timezone)
        )
    }

    static func startSession(displayName: String?, timezone: String) async throws -> SessionDTO {
        try await APIClient.post(
            "/auth/session",
            body: StartSessionBody(displayName: displayName, timezone: timezone)
        )
    }

    static func recordEvent(
        type: String,
        wordId: String?,
        reminderId: String? = nil,
        quizId: String? = nil
    ) async throws {
        try await APIClient.post(
            "/events",
            body: CreateEventBody(
                type: type,
                wordId: wordId,
                reminderId: reminderId,
                quizId: quizId
            )
        )
    }

    static func submitQuiz(
        quizId: String,
        wordId: String,
        answer: String,
        responseTime: Double,
        confidence: Double
    ) async throws -> SubmitQuizDTO {
        try await APIClient.post(
            "/quizzes/\(quizId)/submit",
            body: SubmitQuizBody(
                answer: answer,
                responseTime: responseTime,
                confidence: confidence,
                wordId: wordId
            )
        )
    }
}

extension String {
    /// Saved words are stored in lowercase. The sentence keeps its own capitals.
    var savedForm: String {
        trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

struct CreateWordBody: Encodable {
    let word: String
    let frequency: String
    let context: String?
    let phrase: String?
}

struct CreateEventBody: Encodable {
    let type: String
    let wordId: String?
    let reminderId: String?
    let quizId: String?
}

struct SubmitQuizBody: Encodable {
    let answer: String
    let responseTime: Double
    let confidence: Double
    let wordId: String
}

struct StartSessionBody: Encodable {
    let displayName: String?
    let timezone: String
}

struct DeviceTokenBody: Encodable {
    let token: String
    let timezone: String
}
