import Foundation

/// Project identifiers from repo `.env` (Firebase / App Store Connect).
enum AppConfig {
    static let bundleIdentifier = "com.falteinstudio.wordloop"
    static let developmentTeamID = "3UTQM4DSDC"
    static let firebaseProjectID = "wordloop-497012"
    static let gcpProjectNumber = "617514678877"
    static let apiPrefix = "/api/v1"
    static let cloudRunURL = "https://wordloop-api-bklgorayla-uc.a.run.app"

    /// Override with `LEX_API_BASE_URL` (include `/api/v1`) to use localhost or another host.
    ///
    /// `LEX_REPLAY_ONBOARDING=1` forces the first-run flow on every launch for this run.
    /// Leave it unset to use the Account switch, which is read again each time Lex opens.
    static var apiBaseURL: String {
        if let override = ProcessInfo.processInfo.environment["LEX_API_BASE_URL"], !override.isEmpty {
            return override
        }
        return "\(cloudRunURL)\(apiPrefix)"
    }

}
