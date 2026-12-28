import Foundation
import UserNotifications

/// macOS notifications (low battery)
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    /// nil when running outside an app bundle (`swift run`), where notifications are not available
    private let center: UNUserNotificationCenter? =
        Bundle.main.bundleURL.pathExtension == "app" ? .current() : nil

    func requestPermission() {
        center?.delegate = self
        center?.requestAuthorization(options: [.alert, .sound]) { _, error in
            if let error { NSLog("NovaEQ: notifications not authorized: \(error)") }
        }
    }

    func batteryLow(percent: Int, spare: Int?) {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Headset battery at \(percent)%")
        content.body = spare.map { String(localized: "Swap it now to make it last longer. Spare battery: \($0)%.") }
            ?? String(localized: "Swap it now to make it last longer.")
        content.sound = .default
        center?.add(UNNotificationRequest(identifier: "battery-low", content: content, trigger: nil)) { error in
            if let error { NSLog("NovaEQ: battery notification failed: \(error)") }
        }
    }

    /// Show it even while the panel is open
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list, .sound])
    }
}
