import Foundation

// "Senin için" teklif akışı. İki veri kaynağı vardır:
// 1) Kullanıcının kendi verdiği bilgiler (Tarzım: kalıp, stil, renk, beden) — her zaman.
// 2) Passby içindeki davranış sinyalleri (vitrinde bakılan/denenen/kaydedilen ürünler, durulan vitrinler)
//    — yalnızca kullanıcı "Davranışıma göre kişiselleştir" iznini verdiyse. Sinyaller cihazda kalır,
//    zamanla sönümlenir ve tek dokunuşla sıfırlanabilir.

/// Bir teklifin neden gösterildiği. İlk neden kartta, hepsi "Neden bunu görüyorum?" sayfasında görünür.
enum OfferReason: Hashable {
    case saved
    case triedOn(storeId: String, date: Date)
    case viewed(storeId: String, date: Date)
    case storySeen(storeId: String, date: Date)
    case visitedStore(storeId: String, date: Date)
    /// Recommender nedeni, ör. "style:minimal".
    case profile(String)

    var isBehavioral: Bool {
        switch self {
        case .triedOn, .viewed, .storySeen, .visitedStore: true
        case .saved, .profile: false
        }
    }

    var text: String {
        let catalog = Catalog.shared
        switch self {
        case .saved:
            return String(localized: "Kaydettiklerinde")
        case .triedOn(let storeId, let date):
            let name = catalog.store(storeId)?.name ?? storeId
            return String(localized: "\(name) vitrininde denedin · \(date.formatted(.relative(presentation: .named)))")
        case .viewed(let storeId, let date):
            let name = catalog.store(storeId)?.name ?? storeId
            return String(localized: "\(name) vitrininde baktın · \(date.formatted(.relative(presentation: .named)))")
        case .storySeen(let storeId, let date):
            let name = catalog.store(storeId)?.name ?? storeId
            return String(localized: "\(name) hikâyesinde gördün · \(date.formatted(.relative(presentation: .named)))")
        case .visitedStore(let storeId, _):
            let name = catalog.store(storeId)?.name ?? storeId
            return String(localized: "\(name) vitrininin önünde durdun")
        case .profile(let reason):
            return Recommender.describe(reason)
        }
    }

    var systemImage: String {
        switch self {
        case .saved: "heart.fill"
        case .triedOn: "person.crop.rectangle"
        case .viewed: "eye.fill"
        case .storySeen: "play.circle.fill"
        case .visitedStore: "storefront.fill"
        case .profile: "checkmark"
        }
    }
}

struct Offer: Identifiable, Hashable {
    let look: Look
    let score: Double
    let reasons: [OfferReason]

    var id: String { look.id }
    var store: Store? { Catalog.shared.store(look.store) }
    var percent: Int { store?.offer.percent ?? 0 }
    var discountedPrice: Double { (look.price * Double(100 - percent) / 100).rounded() }
}

/// Davranış sinyallerinden çıkan, zamanla sönümlenen ilgi ağırlıkları.
struct InterestProfile {
    var looks: [String: Double] = [:]
    var stores: [String: Double] = [:]
    var styles: [String: Double] = [:]
    var colors: [String: Double] = [:]
    var categories: [String: Double] = [:]

    var isEmpty: Bool { looks.isEmpty && stores.isEmpty }

    struct Tag: Identifiable, Hashable {
        let id: String
        let title: String
        let systemImage: String
        /// En güçlü ilgiye göre 0…1
        let strength: Double
    }

    /// "İlgi profilin" ekranı için en güçlü ilgi alanları.
    func topTags(limit: Int = 6) -> [Tag] {
        let catalog = Catalog.shared
        var all: [(id: String, title: String, icon: String, weight: Double)] = []
        for (id, weight) in styles { all.append(("style:\(id)", catalog.style(id)?.name ?? id, "sparkles", weight)) }
        for (id, weight) in colors { all.append(("color:\(id)", catalog.color(id)?.name ?? id, "paintpalette.fill", weight)) }
        for (id, weight) in categories { all.append(("category:\(id)", catalog.category(id)?.name ?? id, "tag.fill", weight)) }
        for (id, weight) in stores { all.append(("store:\(id)", catalog.store(id)?.name ?? id, "storefront.fill", weight)) }
        let top = all.sorted { $0.weight > $1.weight }.prefix(limit)
        let maxWeight = top.first?.weight ?? 1
        return top.map { Tag(id: $0.id, title: $0.title, systemImage: $0.icon, strength: $0.weight / maxWeight) }
    }
}

enum OfferFeed {
    /// Bir sinyalin etkisi bu sürede yarıya iner.
    static let halfLife: TimeInterval = 7 * 24 * 3600
    /// Bundan eski sinyaller hiç kullanılmaz.
    static let signalWindow: TimeInterval = 30 * 24 * 3600

    private static let behavioralKinds: Set<ActivityKind> = [.tryOn, .viewed, .storyViewed, .saved, .takeover, .nearby, .couponUsed, .gameWin]

    /// Kişiselleştirmede kullanılabilecek sinyaller (izin, sıfırlama ve zaman penceresi uygulanmış).
    static func signals(for account: Account, now: Date = .now) -> [ActivityEvent] {
        guard account.personalizedOffers else { return [] }
        let since = max(account.interestResetAt ?? .distantPast, now.addingTimeInterval(-signalWindow))
        return account.events.filter { behavioralKinds.contains($0.kind) && $0.date >= since && $0.date <= now }
    }

    static func interests(for account: Account, now: Date = .now) -> InterestProfile {
        let catalog = Catalog.shared
        var profile = InterestProfile()
        for event in signals(for: account, now: now) {
            let decay = pow(0.5, now.timeIntervalSince(event.date) / halfLife)
            let weight: (look: Double, store: Double) = switch event.kind {
            case .tryOn: (6, 1)
            case .saved: (4, 0.5)
            case .viewed: (1.5, 0.3)
            case .storyViewed: (1, 0.2)
            case .takeover: (0, 2)
            case .nearby: (0, 1)
            case .couponUsed: (0, 1.5)
            default: (0, 0.5)
            }
            if let storeId = event.storeId {
                profile.stores[storeId, default: 0] += weight.store * decay
            }
            if let lookId = event.lookId, let look = catalog.look(lookId) {
                profile.looks[lookId, default: 0] += weight.look * decay
                let spill = weight.look * decay * 0.25
                for style in look.styles { profile.styles[style, default: 0] += spill }
                for color in look.colors { profile.colors[color, default: 0] += spill }
                profile.categories[look.category, default: 0] += spill
            }
        }
        return profile
    }

    /// "Senin için" akışı: puana göre sıralı, her mağazadan en fazla `perStore` ürün.
    static func offers(for account: Account, now: Date = .now, limit: Int = 8, perStore: Int = 2) -> [Offer] {
        let catalog = Catalog.shared
        // Akış telefonda hesaplanır; geçmiş alışverişler cihazdan çıkmaz.
        let profile = TakeoverPayload.Profile(account: account, includeIdentity: true)
        let interests = interests(for: account, now: now)
        let signals = signals(for: account, now: now).sorted { $0.date > $1.date }
        let purchased = Set(account.purchases.compactMap(\.lookId))

        let ranked: [Offer] = catalog.looks.compactMap { look in
            guard !purchased.contains(look.id) else { return nil }
            let base = Recommender.score(look, profile)
            // Kalıbı uymayan ya da bedeni olmayan ürünler (eksi puan) akışa girmez.
            guard base.score > -2 else { return nil }

            var score = base.score
            var reasons: [OfferReason] = []
            score += interests.looks[look.id] ?? 0
            score += look.styles.reduce(0) { $0 + (interests.styles[$1] ?? 0) }
            score += look.colors.reduce(0) { $0 + (interests.colors[$1] ?? 0) }
            score += interests.categories[look.category] ?? 0
            let storeInterest = interests.stores[look.store] ?? 0
            score += storeInterest * 0.8

            if let tried = signals.first(where: { $0.kind == .tryOn && $0.lookId == look.id }) {
                reasons.append(.triedOn(storeId: look.store, date: tried.date))
            } else if let seen = signals.first(where: { $0.kind == .viewed && $0.lookId == look.id }) {
                reasons.append(.viewed(storeId: look.store, date: seen.date))
            } else if let story = signals.first(where: { $0.kind == .storyViewed && $0.lookId == look.id }) {
                reasons.append(.storySeen(storeId: look.store, date: story.date))
            }
            if account.isSaved(look.id) {
                score += 5
                reasons.append(.saved)
            }
            if storeInterest >= 0.8,
               let visit = signals.first(where: { [.nearby, .takeover].contains($0.kind) && $0.storeId == look.store }) {
                reasons.append(.visitedStore(storeId: look.store, date: visit.date))
            }
            reasons += base.reasons.map(OfferReason.profile)
            return Offer(look: look, score: score, reasons: reasons)
        }
        .sorted { $0.score == $1.score ? $0.look.id < $1.look.id : $0.score > $1.score }

        var perStoreCount: [String: Int] = [:]
        var result: [Offer] = []
        for offer in ranked where result.count < limit {
            let count = perStoreCount[offer.look.store, default: 0]
            guard count < perStore else { continue }
            perStoreCount[offer.look.store] = count + 1
            result.append(offer)
        }
        return result
    }

    /// Frekans sınırı: telefon kanalı açık mı ve seçilen sıklık aşılmadı mı?
    static func canNotify(_ account: Account, now: Date = .now) -> Bool {
        guard account.offersOnPhone, !account.incognito else { return false }
        let limit = account.adFrequency.limit
        let sent = account.events.filter {
            $0.kind == .offerNotified && now.timeIntervalSince($0.date) < limit.window
        }.count
        return sent < limit.count
    }
}
