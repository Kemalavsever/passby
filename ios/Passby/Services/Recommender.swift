import Foundation

/// Vitrine gönderilecek profil. Paylaşım seviyesine göre FİLTRELENMİŞ halidir:
/// anonim seviyede ad ve alışveriş geçmişi hiç eklenmez.
struct TakeoverPayload: Encodable {
    struct Sizes: Encodable {
        let top: String
        let bottom: String
        let shoe: String
    }

    struct Profile: Encodable {
        let fit: String
        let sizes: Sizes
        let heightCm: Int
        let styles: [String]
        let colors: [String]
        let categories: [String]
        // Yalnızca kişisel seviyede:
        let firstName: String?
        let purchasedLookIds: [String]?
        let purchaseCategories: [String]?
        let loyaltyStores: [String]?

        /// `includeIdentity` false ise ad ve alışveriş geçmişi hiç eklenmez.
        init(account: Account, includeIdentity: Bool) {
            let style = account.style ?? StyleProfile()
            let purchases = account.purchases
            fit = style.fit.rawValue
            sizes = Sizes(top: style.topSize, bottom: style.bottomSize, shoe: style.shoeSize)
            heightCm = Int(style.heightCm)
            styles = style.styleTags
            colors = style.favoriteColors
            categories = style.categories
            firstName = includeIdentity ? account.firstName : nil
            purchasedLookIds = includeIdentity ? purchases.compactMap(\.lookId) : nil
            purchaseCategories = includeIdentity ? Array(Set(purchases.map(\.categoryId))).sorted() : nil
            loyaltyStores = includeIdentity ? Array(Set(purchases.map(\.storeId))).sorted() : nil
        }
    }

    let storeId: String
    let level: String
    let locale: String
    let device: String
    let profile: Profile
    /// Bluetooth el sıkışma kanıtı (yalnızca vitrinin önündeyken; kişisel veri içermez).
    var link: LinkProof?

    init(store: Store, account: Account) {
        storeId = store.id
        level = account.shareLevel.rawValue
        locale = AppLanguage.code
        device = "iPhone"
        profile = Profile(account: account, includeIdentity: account.shareLevel == .personal)
    }

    /// Şeffaflık kaydı için: bu bağlantıda hangi alanlar paylaşıldı?
    var sharedFields: [String] {
        var fields = ["fit", "sizes", "height", "styles", "colors", "categories"]
        if profile.firstName != nil { fields += ["firstName", "purchaseHistory"] }
        return fields
    }
}

struct RankedLook: Codable, Hashable, Identifiable {
    let id: String
    let score: Double
    let reasons: [String]
}

/// Basit, açıklanabilir öneri motoru. Aynı puanlama display/server.mjs içinde de vardır.
enum Recommender {
    static func rank(_ looks: [Look], payload: TakeoverPayload) -> [RankedLook] {
        rank(looks, profile: payload.profile)
    }

    static func rank(_ looks: [Look], profile: TakeoverPayload.Profile) -> [RankedLook] {
        looks.map { score($0, profile) }
            .filter { $0.score > -50 }
            .sorted { $0.score > $1.score }
    }

    static func score(_ look: Look, _ profile: TakeoverPayload.Profile) -> RankedLook {
        var score = 0.0
        var reasons: [String] = []
        for style in look.styles where profile.styles.contains(style) {
            score += 3
            reasons.append("style:\(style)")
        }
        for color in look.colors where profile.colors.contains(color) {
            score += 2
            reasons.append("color:\(color)")
        }
        if profile.categories.contains(look.category) {
            score += 1.5
            reasons.append("category:\(look.category)")
        }
        if ["women", "men"].contains(profile.fit), look.fit != "unisex", look.fit != profile.fit {
            score -= 6
        }
        let size: String? = switch look.sizeKind {
        case .top: profile.sizes.top
        case .bottom: profile.sizes.bottom
        case .shoe: profile.sizes.shoe
        case .none: nil
        }
        if let size {
            if look.sizes.contains(size) {
                score += 1
                reasons.append("size:\(size)")
            } else {
                score -= 2
            }
        }
        if let purchased = profile.purchasedLookIds, purchased.contains(look.id) { score -= 100 }
        if let categories = profile.purchaseCategories, categories.contains(look.category) {
            score += 1
            reasons.append("history:\(look.category)")
        }
        if let stores = profile.loyaltyStores, stores.contains(look.store) { score += 0.5 }
        return RankedLook(id: look.id, score: score, reasons: reasons)
    }

    /// "style:minimal" → "Tarzın: Minimal"
    static func describe(_ reason: String) -> String {
        let parts = reason.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return reason }
        let catalog = Catalog.shared
        switch parts[0] {
        case "style":
            return String(localized: "Tarzın: \(catalog.style(parts[1])?.name ?? parts[1])")
        case "color":
            return String(localized: "Sevdiğin renk: \(catalog.color(parts[1])?.name ?? parts[1])")
        case "category":
            return String(localized: "İlgi alanın: \(catalog.category(parts[1])?.name ?? parts[1])")
        case "size":
            return String(localized: "Bedenin var: \(parts[1])")
        case "history":
            return String(localized: "Geçmiş alışverişlerine uygun")
        default:
            return reason
        }
    }

    /// Çark oyunu için ağırlıklı ödül çekimi (sunucuya ulaşılamazsa yerelde).
    static func drawPrize() -> (index: Int, prize: Prize) {
        let prizes = Catalog.shared.prizes
        let total = prizes.reduce(0) { $0 + $1.weight }
        var roll = Int.random(in: 0..<max(total, 1))
        for (index, prize) in prizes.enumerated() {
            if roll < prize.weight { return (index, prize) }
            roll -= prize.weight
        }
        return (0, prizes[0])
    }
}
