import AuthenticationServices
import CryptoKit
import FirebaseAuth
import FirebaseCore
import Foundation
import GoogleSignIn
import Observation
import UIKit

enum SessionToken {
    nonisolated(unsafe) static var provider: @Sendable () async -> String? = { nil }
}

@MainActor
@Observable
final class AuthSession {
    private(set) var isReady = false
    private(set) var isBusy = false
    private(set) var linkedUserId: String?
    var errorMessage: String?
    private var firebaseUser: User?
    private var appleRawNonce: String?
    private var pendingName: String?
    private var listener: AuthStateDidChangeListenerHandle?

    var isSignedIn: Bool { firebaseUser != nil }

    var email: String? { firebaseUser?.email }

    var sessionKey: String {
        if !isReady { return "booting" }
        return firebaseUser?.uid ?? "signed-out"
    }

    init() {
        SessionToken.provider = {
            await AuthSession.currentIDToken()
        }
        FirebaseBootstrap.configureIfNeeded()
        guard FirebaseApp.app() != nil else {
            isReady = true
            errorMessage = "Firebase isn’t configured in this build."
            return
        }
        listener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                self?.firebaseUser = user
                self?.isReady = true
                if user == nil {
                    self?.linkedUserId = nil
                }
            }
        }
    }

    func handle(_ url: URL) {
        GIDSignIn.sharedInstance.handle(url)
    }

    func signInWithEmail(email: String, password: String, creating: Bool, name: String) async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if creating, !trimmedName.isEmpty {
            pendingName = trimmedName
        }
        errorMessage = nil
        isBusy = true
        defer { isBusy = false }
        do {
            if creating {
                let result = try await Auth.auth().createUser(withEmail: trimmedEmail, password: password)
                if !trimmedName.isEmpty {
                    let change = result.user.createProfileChangeRequest()
                    change.displayName = trimmedName
                    try await change.commitChanges()
                }
            } else {
                _ = try await Auth.auth().signIn(withEmail: trimmedEmail, password: password)
            }
        } catch {
            errorMessage = Self.friendly(error)
        }
    }

    func signInWithGoogle() async {
        errorMessage = nil
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            errorMessage = "Google sign-in isn’t configured."
            return
        }
        guard let presenter = Self.presenter else {
            errorMessage = "Couldn’t open Google sign-in."
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            let googleName = result.user.profile?.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if let googleName, !googleName.isEmpty {
                pendingName = googleName
            }
            guard let idToken = result.user.idToken?.tokenString else {
                errorMessage = "Google didn’t return a sign-in."
                return
            }
            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: result.user.accessToken.tokenString
            )
            _ = try await Auth.auth().signIn(with: credential)
        } catch {
            if Self.isCancellation(error) { return }
            errorMessage = Self.friendly(error)
        }
    }

    func prepareAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        let raw = Self.randomNonce()
        appleRawNonce = raw
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(raw)
    }

    func completeApple(_ result: Result<ASAuthorization, Error>) async {
        switch result {
        case .failure(let error):
            if Self.isCancellation(error) { return }
            errorMessage = "Apple sign-in didn’t finish."
        case .success(let authorization):
            await finishApple(authorization)
        }
    }

    func establishSession() async throws {
        let name = pendingName ?? Auth.auth().currentUser?.displayName
        let session = try await LexAPI.startSession(
            displayName: name,
            timezone: TimeZone.current.identifier
        )
        linkedUserId = session.userId
        pendingName = nil
    }

    func signOut() {
        errorMessage = nil
        try? Auth.auth().signOut()
        GIDSignIn.sharedInstance.signOut()
    }

    private func finishApple(_ authorization: ASAuthorization) async {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = credential.identityToken,
              let token = String(data: tokenData, encoding: .utf8),
              let rawNonce = appleRawNonce else {
            errorMessage = "Apple didn’t return a sign-in."
            return
        }
        if let fullName = credential.fullName {
            let formatted = PersonNameComponentsFormatter().string(from: fullName)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !formatted.isEmpty {
                pendingName = formatted
            }
        }
        isBusy = true
        defer { isBusy = false }
        do {
            let firebaseCredential = OAuthProvider.appleCredential(
                withIDToken: token,
                rawNonce: rawNonce,
                fullName: credential.fullName
            )
            let result = try await Auth.auth().signIn(with: firebaseCredential)
            if result.user.displayName == nil, let fullName = credential.fullName {
                let formatted = PersonNameComponentsFormatter().string(from: fullName)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !formatted.isEmpty {
                    let change = result.user.createProfileChangeRequest()
                    change.displayName = formatted
                    try await change.commitChanges()
                }
            }
        } catch {
            errorMessage = Self.friendly(error)
        }
    }

    nonisolated static func currentIDToken() async -> String? {
        let user: User? = await MainActor.run {
            guard FirebaseApp.app() != nil else { return nil }
            return Auth.auth().currentUser
        }
        guard let user else { return nil }
        return try? await user.getIDToken()
    }

    private static var presenter: UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var controller = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }

    private static func isCancellation(_ error: Error) -> Bool {
        if let signIn = error as? GIDSignInError, signIn.code == .canceled {
            return true
        }
        if let apple = error as? ASAuthorizationError, apple.code == .canceled {
            return true
        }
        return false
    }

    private static func friendly(_ error: Error) -> String {
        let ns = error as NSError
        guard ns.domain == AuthErrorDomain else {
            return "Couldn’t sign in. Try again."
        }
        switch ns.code {
        case 17009, 17004, 17011:
            return "That email and password don’t match."
        case 17007:
            return "An account already uses this email. Sign in instead."
        case 17026:
            return "Use at least 6 characters."
        case 17008:
            return "That email doesn’t look right."
        case 17020:
            return "Could not reach Lex."
        case 17006:
            return "That sign-in method isn’t turned on yet."
        default:
            return "Couldn’t sign in. Try again."
        }
    }

    private static func randomNonce(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length
        while remaining > 0 {
            var randoms = [UInt8](repeating: 0, count: 16)
            let status = SecRandomCopyBytes(kSecRandomDefault, randoms.count, &randoms)
            if status != errSecSuccess { continue }
            for random in randoms {
                if remaining == 0 { break }
                if random < charset.count {
                    result.append(charset[Int(random)])
                    remaining -= 1
                }
            }
        }
        return result
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}
