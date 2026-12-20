import SwiftUI

@main
struct LexApp: App {
    @UIApplicationDelegateAdaptor(LexAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var auth: AuthSession
    @State private var store: AppStore
    @State private var onboarding: OnboardingCoordinator
    @State private var checkedFinishedAccount = false

    init() {
        FirebaseBootstrap.configureIfNeeded()
        OnboardingPreferences.bootstrap()
        _auth = State(initialValue: AuthSession())
        _store = State(initialValue: AppStore())
        _onboarding = State(initialValue: OnboardingCoordinator())
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if !auth.isReady || waitingOnFinishedAccount {
                    LaunchView()
                } else if onboarding.isShowing {
                    OnboardingFlowView()
                } else if auth.isSignedIn {
                    MainTabView()
                } else {
                    LoginView()
                }
            }
            .environment(auth)
            .environment(store)
            .environment(onboarding)
            .onOpenURL { url in
                LexLog.log("app onOpenURL \(url.scheme ?? "nil")://\(url.host ?? "") path=\(url.path)")
                if url.scheme?.lowercased() == "wordloop" {
                    store.acceptSharedCapture(url)
                    return
                }
                auth.handle(url)
            }
            .onReceive(NotificationCenter.default.publisher(for: .lexOpenToday)) { _ in
                store.selectedTab = .today
            }
            .onReceive(NotificationCenter.default.publisher(for: .lexOpenPush)) { _ in
                if let info = PushRegistration.shared.takePendingUserInfo() {
                    store.notePush(info)
                }
            }
            .task(id: auth.sessionKey) {
                guard auth.isReady else { return }
                guard auth.isSignedIn else {
                    checkedFinishedAccount = false
                    store.reset()
                    return
                }
                if await OnboardingProgress.accountHasFinished() {
                    OnboardingPreferences.hasCompleted = true
                    onboarding.dismissedThisLaunch = true
                }
                checkedFinishedAccount = true
                store.restoreShelf(userId: auth.sessionKey)
                do {
                    try await auth.establishSession()
                } catch let error as APIError {
                    if case .http(401, _) = error {
                        auth.signOut()
                        auth.errorMessage = "Sign in again to continue."
                        return
                    }
                    store.errorMessage = error.localizedDescription
                } catch {
                    store.errorMessage = error.localizedDescription
                }
                await store.load()
                if let info = PushRegistration.shared.takePendingUserInfo() {
                    store.notePush(info)
                }
                await onboarding.fulfillIfNeeded(store: store)
                await PushRegistration.shared.prepare(hasWords: !store.words.isEmpty)
            }
            .onChange(of: store.words.count) { _, count in
                guard auth.isSignedIn, count > 0 else { return }
                Task { await PushRegistration.shared.prepare(hasWords: true) }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active, auth.isSignedIn else { return }
                Task { await store.refreshIfStale() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                guard auth.isSignedIn else { return }
                Task { await store.load() }
            }
        }
    }
}

private extension LexApp {
    var waitingOnFinishedAccount: Bool {
        auth.isSignedIn && !OnboardingPreferences.hasCompleted && !checkedFinishedAccount
    }
}

private struct LaunchView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            LexColors.background(for: colorScheme, contrast: contrast).ignoresSafeArea()
            LexMark(size: 96)
        }
    }
}
