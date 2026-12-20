import FirebaseMessaging
import Foundation
import UIKit
import UserNotifications

extension Notification.Name {
    static let lexOpenToday = Notification.Name("lex.openToday")
    static let lexOpenPush = Notification.Name("lex.openPush")
}

final class PushRegistration: NSObject, MessagingDelegate, UNUserNotificationCenterDelegate {
    static let shared = PushRegistration()

    private var latestToken: String?
    private var pendingUserInfo: [AnyHashable: Any]?

    func start() {
        UNUserNotificationCenter.current().delegate = self
        Messaging.messaging().delegate = self
    }

    /// Ask only once the shelf has a word. If permission is already granted, refresh the token.
    func prepare(hasWords: Bool) async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            guard hasWords else { return }
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .badge, .sound]
            )) ?? false
            guard granted else { return }
            UIApplication.shared.registerForRemoteNotifications()
        case .authorized, .provisional, .ephemeral:
            UIApplication.shared.registerForRemoteNotifications()
            await refreshToken()
        default:
            break
        }
    }

    func didRegister(deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
    }

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken, !fcmToken.isEmpty else { return }
        latestToken = fcmToken
        Task { await upload(fcmToken) }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        pendingUserInfo = response.notification.request.content.userInfo
        NotificationCenter.default.post(name: .lexOpenPush, object: nil)
    }

    func takePendingUserInfo() -> [AnyHashable: Any]? {
        let info = pendingUserInfo
        pendingUserInfo = nil
        return info
    }

    func setBadge(_ count: Int) {
        let value = max(count, 0)
        UNUserNotificationCenter.current().setBadgeCount(value)
    }

    private func refreshToken() async {
        if let token = try? await Messaging.messaging().token(), !token.isEmpty {
            latestToken = token
            await upload(token)
        } else if let latestToken {
            await upload(latestToken)
        }
    }

    private func upload(_ token: String) async {
        guard await AuthSession.currentIDToken() != nil else { return }
        do {
            try await LexAPI.registerDevice(token: token, timezone: TimeZone.current.identifier)
        } catch {
            // The next launch retries. A missing token only means no morning note.
        }
    }
}

final class LexAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        FirebaseBootstrap.configureIfNeeded()
        PushRegistration.shared.start()
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        PushRegistration.shared.didRegister(deviceToken: deviceToken)
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        // Simulator and a missing push capability land here. The app still works.
    }
}
