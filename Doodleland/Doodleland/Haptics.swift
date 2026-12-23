import UIKit

enum Haptics {
    private static let impactLight = UIImpactFeedbackGenerator(style: .light)
    private static let impactSoft = UIImpactFeedbackGenerator(style: .soft)
    private static let notifier = UINotificationFeedbackGenerator()

    /// Prime the Taptic engine to remove first-tap latency (kids tap constantly).
    static func prepare() {
        impactLight.prepare(); impactSoft.prepare(); notifier.prepare()
    }
    static func light() { impactLight.impactOccurred(); impactLight.prepare() }
    static func soft() { impactSoft.impactOccurred(); impactSoft.prepare() }
    static func success() { notifier.notificationOccurred(.success) }
}
