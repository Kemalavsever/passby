import Foundation

/// KVKK/GDPR "verilerime erişim" hakkı: hesabın tüm verisini okunabilir JSON olarak dışa aktarır.
/// Şifre özeti (Keychain) dışa aktarılmaz.
enum DataExporter {
    private struct Export: Encodable {
        struct Profile: Encodable {
            let fit: String
            let heightCm: Double
            let weightKg: Double
            let chestCm: Double
            let waistCm: Double
            let hipCm: Double
            let topSize: String
            let bottomSize: String
            let shoeSize: String
            let favoriteColors: [String]
            let styleTags: [String]
            let categories: [String]
        }

        struct Consent: Encodable { let kind: String; let value: String; let date: Date }
        struct CouponItem: Encodable { let code: String; let store: String; let kind: String; let value: Int; let source: String; let expiresAt: Date; let usedAt: Date? }
        struct PurchaseItem: Encodable { let lookId: String?; let store: String; let category: String; let size: String; let price: Double; let date: Date }
        struct Receipt: Encodable { let store: String; let level: String; let fields: [String]; let deliveredToDisplay: Bool; let date: Date }
        struct Event: Encodable { let kind: String; let store: String?; let look: String?; let points: Int; let date: Date }

        let exportedAt: Date
        let email: String
        let fullName: String
        let createdAt: Date
        let points: Int
        let privacy: [String: String]
        let profile: Profile?
        let consents: [Consent]
        let coupons: [CouponItem]
        let purchases: [PurchaseItem]
        let shareReceipts: [Receipt]
        let savedLooks: [String]
        let activity: [Event]
    }

    static func export(_ account: Account) throws -> URL {
        let style = account.style
        let export = Export(
            exportedAt: .now,
            email: account.email,
            fullName: account.fullName,
            createdAt: account.createdAt,
            points: account.points,
            privacy: [
                "shareLevel": account.shareLevel.rawValue,
                "backgroundScanning": account.backgroundScanning ? "on" : "off",
                "incognito": account.incognito ? "on" : "off",
                "demoMode": account.demoMode ? "on" : "off",
                "personalizedOffers": account.personalizedOffers ? "on" : "off",
                "offersOnPhone": account.offersOnPhone ? "on" : "off",
                "offersOnComputer": account.offersOnComputer ? "on" : "off",
                "adFrequency": account.adFrequencyRaw,
                "interestResetAt": account.interestResetAt?.ISO8601Format() ?? "-",
            ],
            profile: style.map {
                Export.Profile(fit: $0.fitRaw, heightCm: $0.heightCm, weightKg: $0.weightKg, chestCm: $0.chestCm,
                               waistCm: $0.waistCm, hipCm: $0.hipCm, topSize: $0.topSize, bottomSize: $0.bottomSize,
                               shoeSize: $0.shoeSize, favoriteColors: $0.favoriteColors, styleTags: $0.styleTags,
                               categories: $0.categories)
            },
            consents: account.consents.sorted { $0.date < $1.date }.map { .init(kind: $0.kindRaw, value: $0.value, date: $0.date) },
            coupons: account.coupons.map { .init(code: $0.code, store: $0.storeId, kind: $0.kindRaw, value: $0.value, source: $0.sourceRaw, expiresAt: $0.expiresAt, usedAt: $0.usedAt) },
            purchases: account.purchases.map { .init(lookId: $0.lookId, store: $0.storeId, category: $0.categoryId, size: $0.size, price: $0.price, date: $0.date) },
            shareReceipts: account.receipts.sorted { $0.date < $1.date }.map { .init(store: $0.storeId, level: $0.levelRaw, fields: $0.fields, deliveredToDisplay: $0.deliveredToDisplay, date: $0.date) },
            savedLooks: account.savedLookIds,
            activity: account.events.sorted { $0.date < $1.date }.map { .init(kind: $0.kindRaw, store: $0.storeId, look: $0.lookId, points: $0.points, date: $0.date) }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let url = FileManager.default.temporaryDirectory.appending(path: "passby-verilerim.json")
        try encoder.encode(export).write(to: url, options: .atomic)
        return url
    }
}
