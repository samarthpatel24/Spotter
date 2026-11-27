import AppKit
import ServiceManagement
@preconcurrency import UserNotifications

/// Banners, only for alert rules with `"show": "banner"`. Permission is asked the first time one fires.
/// Clicking a banner opens that spotter's popover.
@MainActor final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    var onOpen: ((String) -> Void)?
    private var asked = false

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func post(spotter id: String, title: String, body: String) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.userInfo = ["id": id]
        let center = UNUserNotificationCenter.current()
        let send = { center.add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)) }
        guard !asked else { return send() }
        asked = true
        center.requestAuthorization(options: [.alert, .sound]) { ok, _ in if ok { send() } }
    }

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        guard let id = r.notification.request.content.userInfo["id"] as? String else { return }
        await MainActor.run { onOpen?(id) }
    }
}

/// Open at login, through the system's login items (System Settings › General › Login Items lists it).
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    @MainActor static func toggle() {
        do {
            if isOn { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
