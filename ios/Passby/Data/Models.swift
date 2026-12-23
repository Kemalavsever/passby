import Foundation
import SwiftData

// Tüm kullanıcı verisi cihazda, SwiftData ile tutulur. Şifreler burada DEĞİL,
// Keychain'de (PBKDF2 özeti olarak) saklanır — bkz. KeychainStore / PasswordHasher.

enum ShareLevel: String, Codable, CaseIterable {
    /// Yalnızca beden, tarz ve renk tercihleri — kimlik yok.
    case anonymous
    /// Adı ve geçmiş alışverişleri de içerir.
    case personal
}

enum FitPreference: String, Codable, CaseIterable {
    case women, men, unisex, unspecified
}

/// Teklif bildirimlerinin en fazla ne sıklıkla gönderileceği (frekans sınırı).
enum AdFrequency: String, Codable, CaseIterable {
    case rare, normal, often

    /// Sınırın uygulandığı zaman penceresi ve bu pencerede en fazla bildirim sayısı.
    var limit: (window: TimeInterval, count: Int) {
        switch self {
        case .rare: (7 * 24 * 3600, 2)
        case .normal: (24 * 3600, 3)
        case .often: (24 * 3600, 8)
        }
    }
}

@Model
final class Account {
    @Attribute(.unique) var id: UUID
    @Attribute(.unique) var email: String
    var fullName: String
    var createdAt: Date
    var lastLoginAt: Date
    var points: Int
    var hasCompletedSetup: Bool

    // Gizlilik tercihleri
    var shareLevelRaw: String
    var backgroundScanning: Bool
    var incognito: Bool
    var automaticScreenID: UUID?
    var demoMode: Bool

    // Reklam ve teklif tercihleri (v2). Varsayılan değerler eski kayıtların taşınmasını sağlar.
    /// Davranış sinyalleriyle (bakılan, denenen, kaydedilen…) kişiselleştirme. Açık rıza: varsayılan kapalı.
    var personalizedOffers: Bool = false
    var offersOnPhone: Bool = true
    var offersOnComputer: Bool = true
    var adFrequencyRaw: String = AdFrequency.normal.rawValue
    /// Bu tarihten önceki ilgi sinyalleri yok sayılır ("İlgi profilimi sıfırla").
    var interestResetAt: Date?
    var savedLookIds: [String] = []

    @Relationship(deleteRule: .cascade, inverse: \StyleProfile.account) var style: StyleProfile?
    @Relationship(deleteRule: .cascade, inverse: \ConsentRecord.account) var consents: [ConsentRecord] = []
    @Relationship(deleteRule: .cascade, inverse: \Coupon.account) var coupons: [Coupon] = []
    @Relationship(deleteRule: .cascade, inverse: \Purchase.account) var purchases: [Purchase] = []
    @Relationship(deleteRule: .cascade, inverse: \ShareReceipt.account) var receipts: [ShareReceipt] = []
    @Relationship(deleteRule: .cascade, inverse: \ActivityEvent.account) var events: [ActivityEvent] = []

    init(email: String, fullName: String) {
        id = UUID()
        self.email = email
        self.fullName = fullName
        createdAt = .now
        lastLoginAt = .now
        points = 0
        hasCompletedSetup = false
        shareLevelRaw = ShareLevel.anonymous.rawValue
        backgroundScanning = false
        incognito = false
        // Gerçek cihazda varsayılan olarak Bluetooth ile gerçek vitrinler aranır.
        demoMode = !ProximityEngine.bluetoothAvailable
    }

    var shareLevel: ShareLevel {
        get { ShareLevel(rawValue: shareLevelRaw) ?? .anonymous }
        set { shareLevelRaw = newValue.rawValue }
    }

    var adFrequency: AdFrequency {
        get { AdFrequency(rawValue: adFrequencyRaw) ?? .normal }
        set { adFrequencyRaw = newValue.rawValue }
    }

    func isSaved(_ lookId: String) -> Bool {
        savedLookIds.contains(lookId)
    }

    var firstName: String {
        fullName.split(separator: " ").first.map(String.init) ?? fullName
    }

    var initials: String {
        let parts = fullName.split(separator: " ").prefix(2)
        let letters = parts.compactMap(\.first).map { String($0).uppercased() }
        return letters.isEmpty ? "P" : letters.joined()
    }
}

@Model
final class StyleProfile {
    var fitRaw: String
    var heightCm: Double
    var weightKg: Double
    var chestCm: Double
    var waistCm: Double
    var hipCm: Double
    var topSize: String
    var bottomSize: String
    var shoeSize: String
    var favoriteColors: [String]
    var styleTags: [String]
    var categories: [String]
    /// Kullanıcı ölçülerini en az bir kez düzenledi mi?
    var measurementsSet: Bool
    var updatedAt: Date
    var account: Account?

    init() {
        fitRaw = FitPreference.unspecified.rawValue
        heightCm = 172
        weightKg = 68
        chestCm = 94
        waistCm = 80
        hipCm = 98
        topSize = "M"
        bottomSize = "30"
        shoeSize = "41"
        favoriteColors = []
        styleTags = []
        categories = []
        measurementsSet = false
        updatedAt = .now
    }

    var fit: FitPreference {
        get { FitPreference(rawValue: fitRaw) ?? .unspecified }
        set { fitRaw = newValue.rawValue }
    }

    /// Profilin ne kadar dolu olduğu (0…1) — Gardırop ekranındaki halka.
    var completion: Double {
        var score = 0.0
        if fit != .unspecified { score += 1 }
        if !favoriteColors.isEmpty { score += 1 }
        if styleTags.count >= 2 { score += 1 } else if !styleTags.isEmpty { score += 0.5 }
        if !categories.isEmpty { score += 1 }
        if measurementsSet { score += 1 }
        return score / 5
    }

    /// Göğüs ölçüsünden önerilen üst beden.
    var suggestedTopSize: String {
        switch chestCm {
        case ..<84: "XS"
        case ..<92: "S"
        case ..<100: "M"
        case ..<108: "L"
        case ..<116: "XL"
        default: "XXL"
        }
    }
}

enum ConsentKind: String, Codable, CaseIterable {
    case terms, shareLevel, bluetooth, location, localNetwork, notifications, camera, background, incognito, demoMode
    case personalization, offersOnPhone, offersOnComputer, adFrequency, interestReset
}

/// Yalnızca eklenen (silinmeyen) izin geçmişi — KVKK/GDPR hesap verebilirliği için.
@Model
final class ConsentRecord {
    var id: UUID
    var kindRaw: String
    var value: String
    var date: Date
    var account: Account?

    init(kind: ConsentKind, value: String) {
        id = UUID()
        kindRaw = kind.rawValue
        self.value = value
        date = .now
    }

    var kind: ConsentKind { ConsentKind(rawValue: kindRaw) ?? .terms }
}

enum CouponSource: String, Codable {
    case welcome, game, takeover
}

@Model
final class Coupon {
    var id: UUID
    var code: String
    var storeId: String
    /// "percent" veya "shipping"
    var kindRaw: String
    var value: Int
    var sourceRaw: String
    var createdAt: Date
    var expiresAt: Date
    var usedAt: Date?
    var account: Account?

    init(code: String, storeId: String, kind: String, value: Int, source: CouponSource, expiresAt: Date, createdAt: Date = .now) {
        id = UUID()
        self.code = code
        self.storeId = storeId
        kindRaw = kind
        self.value = value
        sourceRaw = source.rawValue
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }

    var source: CouponSource { CouponSource(rawValue: sourceRaw) ?? .game }
    var isUsed: Bool { usedAt != nil }
    var isExpired: Bool { usedAt == nil && expiresAt < .now }
    var isActive: Bool { usedAt == nil && expiresAt >= .now }
    /// 24 saatten az kaldıysa "bitiyor" sayılır.
    var isExpiringSoon: Bool { isActive && expiresAt.timeIntervalSinceNow < 24 * 3600 }
    var qrPayload: String { "passby://coupon/\(code)" }
}

@Model
final class Purchase {
    var id: UUID
    var lookId: String?
    var storeId: String
    var categoryId: String
    var price: Double
    var size: String
    var date: Date
    var account: Account?

    init(lookId: String?, storeId: String, categoryId: String, price: Double, size: String, date: Date) {
        id = UUID()
        self.lookId = lookId
        self.storeId = storeId
        self.categoryId = categoryId
        self.price = price
        self.size = size
        self.date = date
    }
}

/// "Bu vitrine ne gönderildi?" — her vitrin bağlantısında paylaşılan alanların kaydı.
@Model
final class ShareReceipt {
    var id: UUID
    var storeId: String
    var levelRaw: String
    var fields: [String]
    var date: Date
    /// Gerçek vitrin sunucusuna mı gitti, yoksa çevrimdışı önizlemede mi kaldı?
    var deliveredToDisplay: Bool
    var account: Account?

    init(storeId: String, level: ShareLevel, fields: [String], deliveredToDisplay: Bool) {
        id = UUID()
        self.storeId = storeId
        levelRaw = level.rawValue
        self.fields = fields
        date = .now
        self.deliveredToDisplay = deliveredToDisplay
    }

    var level: ShareLevel { ShareLevel(rawValue: levelRaw) ?? .anonymous }
}

enum ActivityKind: String, Codable {
    case signup, nearby, takeover, tryOn, gameWin, couponUsed
    /// Canlı oturumda vitrinde gösterilen ürün, kaydedilen ürün, gönderilen teklif bildirimi.
    case viewed, saved, offerNotified
    /// Vitrin hikâyesinde görülen ürün.
    case storyViewed
}

@Model
final class ActivityEvent {
    var id: UUID
    var kindRaw: String
    var storeId: String?
    var lookId: String?
    var points: Int
    var date: Date
    var account: Account?

    init(kind: ActivityKind, storeId: String?, lookId: String? = nil, points: Int) {
        id = UUID()
        kindRaw = kind.rawValue
        self.storeId = storeId
        self.lookId = lookId
        self.points = points
        date = .now
    }

    var kind: ActivityKind { ActivityKind(rawValue: kindRaw) ?? .nearby }
}

enum PassbySchema {
    static let models: [any PersistentModel.Type] = [
        Account.self, StyleProfile.self, ConsentRecord.self, Coupon.self,
        Purchase.self, ShareReceipt.self, ActivityEvent.self,
    ]
}
