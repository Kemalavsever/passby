import Foundation
import SwiftData
import Testing
@testable import Passby

// MARK: - Güvenlik

struct SecurityTests {
    @Test func passwordVerifiesOnlyWithTheRightPassword() {
        let password = UUID().uuidString
        let record = PasswordHasher.makeRecord(password: password)
        #expect(PasswordHasher.verify(password, against: record))
        #expect(!PasswordHasher.verify("yanlis1234", against: record))
        #expect(record.algorithm == "PBKDF2-SHA256")
        #expect(record.salt.count == 16)
        #expect(record.hash.count == 32)
    }

    @Test func samePasswordGetsDifferentSaltAndHash() {
        let a = PasswordHasher.makeRecord(password: "ayniSifre1")
        let b = PasswordHasher.makeRecord(password: "ayniSifre1")
        #expect(a.salt != b.salt)
        #expect(a.hash != b.hash)
    }

    @Test(arguments: [
        ("kemal@passby.test", true),
        ("  Kemal@Passby.Test ", true),
        ("kemal@passby", false),
        ("kemal.passby.test", false),
    ])
    func emailValidation(input: String, isValid: Bool) {
        #expect(AuthValidator.isValidEmail(AuthValidator.normalize(input)) == isValid)
    }

    @Test func passwordRules() {
        #expect(!AuthValidator.isAcceptable("kisa1"))
        #expect(!AuthValidator.isAcceptable("sadeceharf"))
        #expect(!AuthValidator.isAcceptable("12345678"))
        #expect(AuthValidator.isAcceptable("abcdefg1"))
        #expect(AuthValidator.strength("") == 0)
        #expect(AuthValidator.strength("Vitrin-2026!") == 3)
    }
}

// MARK: - Gizlilik ve öneriler

@MainActor
struct PrivacyAndRecommendationTests {
    /// Bellekte çalışan veritabanı; test boyunca yaşaması için yapının özelliği olarak tutulur.
    private let container: ModelContainer

    init() throws {
        container = try ModelContainer(
            for: Schema(PassbySchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func makeAccount(level: ShareLevel) -> Account {
        let account = Account(email: "test@passby.test", fullName: "Deniz Test")
        container.mainContext.insert(account)
        SeedData.populate(account, in: container.mainContext)
        account.shareLevel = level
        account.style?.styleTags = ["minimal", "classic"]
        account.style?.favoriteColors = ["denim"]
        return account
    }

    @Test func anonymousPayloadNeverContainsIdentity() throws {
        let account = makeAccount(level: .anonymous)
        let payload = TakeoverPayload(store: Catalog.shared.store("kavak")!, account: account)
        #expect(payload.level == "anonymous")
        #expect(payload.profile.firstName == nil)
        #expect(payload.profile.purchasedLookIds == nil)
        #expect(payload.profile.purchaseCategories == nil)
        #expect(!payload.sharedFields.contains("firstName"))

        let json = String(decoding: try JSONEncoder().encode(payload), as: UTF8.self)
        #expect(!json.contains("Deniz"))
        #expect(!json.contains("test@passby.test"))
    }

    @Test func personalPayloadIncludesNameAndHistory() throws {
        let account = makeAccount(level: .personal)
        let payload = TakeoverPayload(store: Catalog.shared.store("kavak")!, account: account)
        #expect(payload.profile.firstName == "Deniz")
        #expect(payload.profile.purchasedLookIds?.contains("kavak-01") == true)
        #expect(payload.sharedFields.contains("purchaseHistory"))
    }

    @Test func alreadyPurchasedLooksAreNotRecommended() throws {
        let account = makeAccount(level: .personal)
        let payload = TakeoverPayload(store: Catalog.shared.store("kavak")!, account: account)
        let ranked = Recommender.rank(Catalog.shared.looks(for: "kavak"), payload: payload)
        #expect(!ranked.map(\.id).contains("kavak-01"))
        #expect(ranked.map(\.score) == ranked.map(\.score).sorted(by: >))
    }

    @Test func matchingStyleRanksFirstWithReasons() throws {
        let account = makeAccount(level: .anonymous)
        let payload = TakeoverPayload(store: Catalog.shared.store("kavak")!, account: account)
        let top = try #require(Recommender.rank(Catalog.shared.looks(for: "kavak"), payload: payload).first)
        #expect(top.id == "kavak-01") // minimal + klasik + denim
        #expect(top.reasons.contains("style:minimal"))
        #expect(top.reasons.contains("color:denim"))
    }
}

// MARK: - Katalog, kupon, çark

@MainActor
struct CatalogTests {
    @Test func everyLookPointsToAStoreGarmentAndColors() {
        let catalog = Catalog.shared
        for look in catalog.looks {
            #expect(catalog.store(look.store) != nil, "\(look.id): mağaza yok")
            #expect(catalog.garment(for: look) != nil || look.imageURL != nil, "\(look.id): ne çizim ne fotoğraf var")
            #expect(look.colors.allSatisfy { catalog.color($0) != nil }, "\(look.id): bilinmeyen renk")
            #expect(look.styles.allSatisfy { catalog.style($0) != nil }, "\(look.id): bilinmeyen stil")
        }
        #expect(catalog.stores.count == 8)
        // Gerçek marka mağazaları: ürünleri fotoğraflı ve markanın sitesine bağlı.
        for brand in ["koton", "kigili"] {
            let looks = catalog.looks(for: brand)
            #expect(!looks.isEmpty, "\(brand): ürün yok")
            #expect(looks.allSatisfy { $0.imageURL != nil && $0.productURL != nil })
        }
        #expect(catalog.prizes.reduce(0) { $0 + $1.weight } == 100)
    }

    @Test func couponCodesFollowTheFormat() {
        for store in Catalog.shared.stores {
            let code = CouponCode.make(storeId: store.id)
            #expect(code.range(of: #"^PB-[A-Z]{3}-[A-HJ-NP-Z2-9]{4}$"#, options: .regularExpression) != nil, "\(code)")
        }
    }

    @Test(arguments: 0..<6)
    func wheelLandsUnderThePointer(prizeIndex: Int) async {
        let game = WheelGame()
        game.start()
        let frozen = game.freeze()
        await game.land(on: prizeIndex, from: frozen, settleTime: 0)
        let segment = 360.0 / Double(Catalog.shared.prizes.count)
        let pointerAngle = (game.angle + Double(prizeIndex) * segment + segment / 2).truncatingRemainder(dividingBy: 360)
        #expect(abs(pointerAngle) < 0.001)
        #expect(game.angle >= frozen + 720)
    }
}

// MARK: - "Senin için" akışı, ilgi sinyalleri, frekans sınırı

@MainActor
struct OfferFeedTests {
    private let container: ModelContainer
    private let account: Account

    init() throws {
        container = try ModelContainer(
            for: Schema(PassbySchema.models),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        account = Account(email: "feed@passby.test", fullName: "Deniz Test")
        container.mainContext.insert(account)
        account.style = StyleProfile()
        account.style?.styleTags = ["minimal"]
    }

    private func record(_ kind: ActivityKind, store: String, look: String? = nil, ago: TimeInterval = 0) {
        let event = ActivityEvent(kind: kind, storeId: store, lookId: look, points: 0)
        event.date = .now.addingTimeInterval(-ago)
        container.mainContext.insert(event)
        event.account = account
    }

    @Test func behaviourIsIgnoredWithoutConsent() {
        record(.tryOn, store: "lune", look: "lune-01")
        #expect(!account.personalizedOffers, "Açık rıza: kişiselleştirme varsayılan olarak kapalı")
        #expect(OfferFeed.interests(for: account).isEmpty)
        let offers = OfferFeed.offers(for: account, limit: 24, perStore: 24)
        #expect(offers.allSatisfy { !$0.reasons.contains(where: \.isBehavioral) })
    }

    @Test func triedOnLookRisesToTheTopWithAReason() throws {
        account.personalizedOffers = true
        record(.tryOn, store: "lune", look: "lune-01", ago: 3600)
        let top = try #require(OfferFeed.offers(for: account).first)
        #expect(top.id == "lune-01")
        guard case .triedOn(let storeId, _) = top.reasons.first else {
            Issue.record("İlk neden 'denedin' olmalı: \(top.reasons)")
            return
        }
        #expect(storeId == "lune")
    }

    @Test func resetAndOldSignalsAreIgnored() {
        account.personalizedOffers = true
        record(.tryOn, store: "lune", look: "lune-01", ago: 40 * 24 * 3600) // 30 günlük pencerenin dışında
        #expect(OfferFeed.interests(for: account).isEmpty)
        record(.tryOn, store: "lune", look: "lune-01", ago: 60)
        #expect(!OfferFeed.interests(for: account).isEmpty)
        account.interestResetAt = .now
        #expect(OfferFeed.interests(for: account).isEmpty)
    }

    @Test func feedLimitsItemsPerStore() {
        let offers = OfferFeed.offers(for: account, limit: 24, perStore: 2)
        let counts = Dictionary(grouping: offers, by: \.look.store).mapValues(\.count)
        #expect(counts.values.allSatisfy { $0 <= 2 })
    }

    @Test func notificationFrequencyCapIsRespected() {
        account.adFrequency = .rare // haftada en fazla 2
        #expect(OfferFeed.canNotify(account))
        record(.offerNotified, store: "kavak", ago: 3600)
        record(.offerNotified, store: "mono", ago: 2 * 24 * 3600)
        #expect(!OfferFeed.canNotify(account))
        account.adFrequency = .normal // günde en fazla 3; son 24 saatte 1 tane var
        #expect(OfferFeed.canNotify(account))
        account.offersOnPhone = false
        #expect(!OfferFeed.canNotify(account))
    }
}

// MARK: - QR / passby:// bağlantıları

@MainActor
struct PassbyLinkTests {
    @Test func parsesScreenLinksAndCodes() throws {
        let url = try #require(URL(string: "passby://connect?s=kavak&t=ab12cd34"))
        #expect(PassbyLink.parse(url) == .screen(storeId: "kavak", token: "ab12cd34"))
        #expect(PassbyLink.parse(code: " KAVAK ") == .screen(storeId: "kavak", token: nil))
        #expect(PassbyLink.parse(code: "passby://connect?s=mono") == .screen(storeId: "mono", token: nil))
        // Vitrindeki uygulamasız QR (Passby Web) — uygulama varsa aynı ekrana uygulamayla bağlanır.
        #expect(PassbyLink.parse(code: "http://10.0.0.5:8787/w?s=koton&t=wLCoOtZ0Eo") == .screen(storeId: "koton", token: "wLCoOtZ0Eo"))
        #expect(PassbyLink.parse(code: "https://abc.trycloudflare.com/w?s=kigili&n=xyz") == .screen(storeId: "kigili", token: nil))
    }

    @Test func rejectsUnknownScreensAndForeignLinks() throws {
        #expect(PassbyLink.parse(code: "yokboylebirvitrin") == nil)
        #expect(PassbyLink.parse(try #require(URL(string: "https://example.com/connect?s=kavak"))) == nil)
        #expect(PassbyLink.parse(try #require(URL(string: "passby://coupon/PB-KAV-AB12"))) == nil)
        #expect(PassbyLink.parse(code: "https://example.com/w?s=yokboyle") == nil)
    }
}

// MARK: - Passby Link (Bluetooth el sıkışma)

@MainActor
struct PassbyLinkBluetoothTests {
    @Test func nonceCarriesTimestampAndRandomness() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let a = LinkScanner.makeNonce(now: now)
        let b = LinkScanner.makeNonce(now: now)
        #expect(a.count == 16)
        #expect(a.prefix(8) == b.prefix(8))
        #expect(a != b)
        let milliseconds = a.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        #expect(milliseconds == 1_800_000_000_000)
    }

    @Test(arguments: [("PB KAVAK", "kavak"), ("PB MONO", "mono"), ("PB YOK", nil), ("Kavak", nil), (nil, nil)] as [(String?, String?)])
    func storeIdFromAdvertisedName(name: String?, expected: String?) {
        #expect(LinkScanner.storeId(fromLocalName: name) == expected)
    }

    @Test func signalStrengthMapsToDistance() {
        let screen = LinkedScreen(id: UUID(), rssi: -59, lastSeen: .now)
        #expect(abs(screen.distance - 1) < 0.001)
        var far = screen
        far.rssi = -79
        #expect(abs(far.distance - 10) < 0.001)
    }

    @Test func takeoverOmitsLinkUnlessPresent() throws {
        let container = try ModelContainer(for: Schema(PassbySchema.models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let account = Account(email: "link@passby.test", fullName: "Deniz Test")
        container.mainContext.insert(account)
        var payload = TakeoverPayload(store: Catalog.shared.store("kavak")!, account: account)
        #expect(!String(decoding: try JSONEncoder().encode(payload), as: UTF8.self).contains("\"link\""))
        payload.link = LinkProof(nonce: String(repeating: "0", count: 32), proof: String(repeating: "a", count: 64))
        let json = String(decoding: try JSONEncoder().encode(payload), as: UTF8.self)
        #expect(json.contains("\"via\":\"bluetooth\""))
        #expect(!json.contains("Deniz"))
    }
}
