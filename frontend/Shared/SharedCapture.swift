import Foundation
import os

enum LexLog {
    private static let logger = Logger(subsystem: "com.falteinstudio.wordloop", category: "share")

    static func log(_ message: String) {
        logger.log("\(message, privacy: .public)")
        NSLog("[LexShare] %@", message)
    }
}

/// Passage shared from the Lex share extension into the app.
enum SharedCapture {
    static let appGroupID = "group.com.falteinstudio.wordloop"
    static let openURL = URL(string: "wordloop://capture")!

    private static let textKey = "pendingSharedText"
    private static let dateKey = "pendingSharedTextAt"
    private static let maxCharacters = 8_000
    private static let urlCharacterLimit = 3_000
    /// Long enough to finish sign-in, short enough that an abandoned share does not open later.
    private static let maxAge: TimeInterval = 30 * 60

    static func isCaptureURL(_ url: URL) -> Bool {
        guard url.scheme?.caseInsensitiveCompare("wordloop") == .orderedSame else { return false }
        if url.host?.caseInsensitiveCompare("capture") == .orderedSame { return true }
        return url.path.caseInsensitiveCompare("/capture") == .orderedSame
    }

    static func save(_ text: String) {
        guard let text = normalize(text) else {
            LexLog.log("save skipped: text empty after trim")
            return
        }
        guard let defaults else {
            LexLog.log("save failed: no UserDefaults for \(appGroupID)")
            return
        }
        defaults.set(text, forKey: textKey)
        defaults.set(Date().timeIntervalSince1970, forKey: dateKey)
        defaults.synchronize()
        let readBack = defaults.string(forKey: textKey)?.count ?? 0
        LexLog.log("saved \(text.count) chars to \(appGroupID), read back \(readBack)")
    }

    /// Stored passage, if it is still fresh. Does not remove it.
    static func peek() -> String? {
        guard let defaults else { return nil }
        guard let text = defaults.string(forKey: textKey) else { return nil }
        let savedAt = defaults.double(forKey: dateKey)
        if savedAt > 0, Date().timeIntervalSince1970 - savedAt > maxAge {
            clear()
            return nil
        }
        return normalize(text)
    }

    /// App Group passage when it is available, otherwise the text carried on the open URL.
    static func phrase(from url: URL) -> String? {
        if let stored = peek() { return stored }
        return queryText(from: url)
    }

    static func clear() {
        guard let defaults else { return }
        defaults.removeObject(forKey: textKey)
        defaults.removeObject(forKey: dateKey)
    }

    static func makeOpenURL(text: String?) -> URL {
        guard let raw = text, let text = normalize(raw) else { return openURL }
        let carried = text.count <= urlCharacterLimit
            ? text
            : String(text.prefix(urlCharacterLimit))
        var components = URLComponents()
        components.scheme = "wordloop"
        components.host = "capture"
        components.queryItems = [URLQueryItem(name: "text", value: carried)]
        return components.url ?? openURL
    }

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    private static func queryText(from url: URL) -> String? {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        guard let value = items.first(where: { $0.name == "text" })?.value else { return nil }
        return normalize(value)
    }

    private static func normalize(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.count <= maxCharacters { return trimmed }
        return String(trimmed.prefix(maxCharacters)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
