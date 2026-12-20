import UIKit

enum LexHaptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func soft() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    /// A card has settled into place. Quiet, and only once.
    static func settle() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.45)
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
