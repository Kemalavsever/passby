import Foundation
import SwiftData

enum CouponCode {
    private static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    /// Örn. PB-KAV-7XQ2
    static func make(storeId: String) -> String {
        let prefix = (Catalog.shared.store(storeId)?.name ?? storeId)
            .folding(options: .diacriticInsensitive, locale: .init(identifier: "en"))
            .uppercased()
            .filter(\.isLetter)
            .prefix(3)
        let suffix = String((0..<4).map { _ in alphabet.randomElement()! })
        return "PB-\(prefix)-\(suffix)"
    }
}

/// Yeni hesaba demo için örnek geçmiş alışveriş, kupon ve profil ekler.
enum SeedData {
    static func populate(_ account: Account, in context: ModelContext) {
        let style = StyleProfile()
        context.insert(style)
        account.style = style

        let day: TimeInterval = 24 * 3600
        let purchases: [(String, String, Double)] = [
            ("kavak-01", "32", 142),
            ("mono-01", "M", 64),
            ("lune-02", "42", 25),
            ("atlas-01", "M", 9),
        ]
        for (lookId, size, daysAgo) in purchases {
            guard let look = Catalog.shared.look(lookId) else { continue }
            let purchase = Purchase(
                lookId: look.id, storeId: look.store, categoryId: look.category,
                price: look.price, size: size, date: .now.addingTimeInterval(-daysAgo * day)
            )
            context.insert(purchase)
            purchase.account = account
        }

        let coupons = [
            Coupon(code: CouponCode.make(storeId: "mono"), storeId: "mono", kind: "percent", value: 15,
                   source: .welcome, expiresAt: .now.addingTimeInterval(2 * 3600 + 14 * 60)),
            Coupon(code: CouponCode.make(storeId: "kavak"), storeId: "kavak", kind: "percent", value: 10,
                   source: .welcome, expiresAt: .now.addingTimeInterval(5 * day)),
            Coupon(code: CouponCode.make(storeId: "lune"), storeId: "lune", kind: "shipping", value: 0,
                   source: .welcome, expiresAt: .now.addingTimeInterval(20 * day),
                   createdAt: .now.addingTimeInterval(-10 * day)),
        ]
        coupons[2].usedAt = .now.addingTimeInterval(-3 * day)
        for coupon in coupons {
            context.insert(coupon)
            coupon.account = account
        }

        let terms = ConsentRecord(kind: .terms, value: "v1")
        context.insert(terms)
        terms.account = account

        let welcome = ActivityEvent(kind: .signup, storeId: nil, points: 250)
        context.insert(welcome)
        welcome.account = account
        account.points = 250
    }
}
