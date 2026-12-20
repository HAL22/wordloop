import Foundation

enum MockData {
    static let featuredWord = WordItem(
        id: "featured",
        word: "Ephemeral",
        pronunciation: "/ɪˈfem(ə)rəl/",
        definition: "Lasting for a very short time.",
        simplifiedMeaning: "Something that doesn't last long.",
        exampleUsage: "The beauty of sunsets is ephemeral.",
        exampleUsages: ["The beauty of sunsets is ephemeral."],
        emotionalAssociation: "Like cherry blossoms — beautiful because they vanish.",
        state: .reinforcing,
        memoryScore: 0.72,
        createdAt: Date().addingTimeInterval(-86400 * 5),
        isFavorite: false
    )

    static let serendipity = WordItem(
        id: "serendipity",
        word: "Serendipity",
        pronunciation: "/ˌserənˈdipədē/",
        definition: "Finding something good unexpectedly.",
        simplifiedMeaning: "Unexpectedly discovering something wonderful.",
        exampleUsage: "The encounter was pure serendipity.",
        exampleUsages: ["The encounter was pure serendipity."],
        emotionalAssociation: "Feels like finding money in an old jacket pocket.",
        state: .new,
        memoryScore: 0.45,
        createdAt: Date(),
        isFavorite: true
    )

    static let miniStats: [MiniStat] = [
        MiniStat(title: "Due Today", value: "7"),
        MiniStat(title: "Retention", value: "84%"),
        MiniStat(title: "Streak", value: "12"),
        MiniStat(title: "New", value: "4")
    ]

    static let feed: [FeedItem] = [
        FeedItem(
            id: "feed-1",
            kind: .reminder,
            title: "Ephemeral",
            subtitle: "Return",
            preview: "The beauty of sunsets is ephemeral."
        ),
        FeedItem(
            id: "feed-2",
            kind: .quiz,
            title: "Taciturn",
            subtitle: "Recall",
            preview: "Which meaning best matches this word?"
        ),
        FeedItem(
            id: "feed-3",
            kind: .progress,
            title: "Sonder",
            subtitle: "Milestone",
            preview: "You retained ‘sonder’ for 30 days."
        )
    ]

    static let libraryWords: [WordItem] = [
        featuredWord,
        serendipity,
        WordItem(
            id: "sonder",
            word: "Sonder",
            pronunciation: "/ˈsɒndə/",
            definition: "The realization that each passerby has a life as vivid as your own.",
            simplifiedMeaning: "Everyone has their own rich inner world.",
            exampleUsage: "Standing in the crowd, she felt a wave of sonder.",
            exampleUsages: ["Standing in the crowd, she felt a wave of sonder."],
            emotionalAssociation: "Standing at a window watching city lights.",
            state: .stable,
            memoryScore: 0.91,
            createdAt: Date().addingTimeInterval(-86400 * 45),
            isFavorite: true
        ),
        WordItem(
            id: "taciturn",
            word: "Taciturn",
            pronunciation: "/ˈtasɪtərn/",
            definition: "Reserved or saying little.",
            simplifiedMeaning: "Quiet and not inclined to talk much.",
            exampleUsage: "The taciturn guide answered only when asked.",
            exampleUsages: ["The taciturn guide answered only when asked."],
            emotionalAssociation: "A still lake before dawn.",
            state: .fragile,
            memoryScore: 0.38,
            createdAt: Date().addingTimeInterval(-86400 * 3),
            isFavorite: false
        )
    ]

    static let insightMetrics: [InsightMetric] = [
        InsightMetric(title: "Retention", value: "84%", trend: "+6% this month"),
        InsightMetric(title: "Memory strength", value: "Strong", trend: "Steady growth"),
        InsightMetric(title: "Consistency", value: "12 days", trend: "Personal best"),
        InsightMetric(title: "Mastered", value: "18", trend: "3 this month")
    ]

    static let retentionTrend: [RetentionPoint] = [
        RetentionPoint(label: "Mon", value: 0.62),
        RetentionPoint(label: "Tue", value: 0.68),
        RetentionPoint(label: "Wed", value: 0.71),
        RetentionPoint(label: "Thu", value: 0.75),
        RetentionPoint(label: "Fri", value: 0.78),
        RetentionPoint(label: "Sat", value: 0.82),
        RetentionPoint(label: "Sun", value: 0.84)
    ]

    static let recognitionQuiz = QuizQuestion(
        type: .definition,
        prompt: "Which meaning belongs to “ephemeral”?",
        options: [
            "Lasting for a very short time",
            "Extremely durable",
            "Deliberately hidden",
            "Overflowing with joy"
        ],
        correctIndex: 0
    )

    static let contextualQuiz = QuizQuestion(
        type: .contextual,
        prompt: "By noon the _____ mist had lifted.",
        options: ["ephemeral", "taciturn", "candid", "sonder"],
        correctIndex: 0
    )

    static let recallQuiz = QuizQuestion(
        type: .activeRecall,
        prompt: "A short-lived moment is ______.",
        options: ["ephemeral", "permanent", "taciturn", "sonder"],
        correctIndex: 0
    )

    static func greeting() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Good night"
        }
    }
}
