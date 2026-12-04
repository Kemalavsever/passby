import Foundation
import Observation
import UserNotifications

/// Yakınlık bildirimleri. Uygulama açıkken sistem bildirimi yerine uygulama içi banner gösterilir.
@Observable
final class NotificationService: NSObject {
    /// Bildirime dokunulduğunda açılacak mağaza.
    var pendingStoreId: String?

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func notifyNearby(_ store: Store) {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "\(store.name) vitrini seni fark etti")
        content.body = String(localized: "Şu an \(store.name) mağazasının önündesin. Vitrine bak ve sana özel %\(store.offer.percent) indirim kodunu yakala!")
        content.sound = .default
        content.userInfo = ["storeId": store.id]
        let request = UNNotificationRequest(identifier: "nearby-\(store.id)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    private func open(storeId: String) {
        pendingStoreId = storeId
    }
}

extension NotificationService: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        // Ön plandayken kendi banner'ımız görünür; sistem bildirimi yalnızca listeye düşer.
        [.list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let storeId = response.notification.request.content.userInfo["storeId"] as? String else { return }
        await MainActor.run { self.open(storeId: storeId) }
    }
}
