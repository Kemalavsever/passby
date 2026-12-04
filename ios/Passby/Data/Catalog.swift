import SwiftUI

// shared/catalog.json — iOS uygulaması ve web vitrin sunucusunun ortak tek veri kaynağı.

enum AppLanguage {
    /// Uygulamanın o an kullandığı dil ("tr" veya "en"). iOS'un uygulama başı dil ayarını izler.
    static var code: String {
        let first = Bundle.main.preferredLocalizations.first ?? "tr"
        return first.hasPrefix("en") ? "en" : "tr"
    }

    static var isEnglish: Bool { code == "en" }
}

struct LocalizedText: Codable, Hashable {
    let tr: String
    let en: String

    var text: String { AppLanguage.isEnglish ? en : tr }
}

struct Store: Codable, Identifiable, Hashable {
    enum Side: String, Codable { case left, right }

    struct Offer: Codable, Hashable {
        let percent: Int
        let text: LocalizedText
    }

    let id: String
    let name: String
    let monogram: String
    let accent: String
    let category: LocalizedText
    let tagline: LocalizedText
    let offer: Offer
    let streetX: Double
    let side: Side

    var accentColor: Color { Color(hexString: accent) }

    /// "%20" (TR) / "20%" (EN)
    var percentText: String { AppLanguage.isEnglish ? "\(offer.percent)%" : "%\(offer.percent)" }
}

struct CatalogItem: Codable, Identifiable, Hashable {
    let id: String
    let tr: String
    let en: String

    var name: String { AppLanguage.isEnglish ? en : tr }
}

struct ColorSwatch: Codable, Identifiable, Hashable {
    let id: String
    let hex: String
    let tr: String
    let en: String

    var name: String { AppLanguage.isEnglish ? en : tr }
    var color: Color { Color(hexString: hex) }
}

struct Garment: Codable, Hashable {
    let slot: String
    let path: String
    let detail: String?
}

struct MannequinSpec: Codable {
    let box: [Double]
    let head: [Double]
    let body: String
    let slots: [String: [Double]]
}

struct Look: Codable, Identifiable, Hashable {
    let id: String
    let store: String
    /// Çizim (SVG) kıyafet; gerçek marka ürünlerinde nil, onların yerine fotoğraf var.
    let garment: String?
    /// Gerçek ürün fotoğrafı (Koton, Kiğılı — markanın CDN'inden canlı yüklenir).
    let image: String?
    let images: [String]?
    /// Ürünün markanın sitesindeki sayfası.
    let url: String?
    let colors: [String]
    let styles: [String]
    let category: String
    let fit: String
    let price: Double
    let sizes: [String]
    let name: LocalizedText
}

struct Prize: Codable, Identifiable, Hashable {
    let id: String
    let kind: String
    let value: Int
    let weight: Int
    let label: LocalizedText
}

struct SizeTables: Codable {
    let top: [String]
    let bottom: [String]
    let shoe: [String]
}

struct Street: Codable {
    let name: LocalizedText
    let length: Double
}

struct Catalog: Codable {
    let version: Int
    let currency: String
    let street: Street
    let stores: [Store]
    let styles: [CatalogItem]
    let colors: [ColorSwatch]
    let categories: [CatalogItem]
    let sizes: SizeTables
    let garments: [String: Garment]
    let mannequin: MannequinSpec
    let looks: [Look]
    let prizes: [Prize]
    let couponMinutes: [String: Int]

    static let shared: Catalog = {
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: data)
        else {
            fatalError("catalog.json paketlenmemiş ya da bozuk")
        }
        return catalog
    }()

    func store(_ id: String) -> Store? { stores.first { $0.id == id } }
    func look(_ id: String) -> Look? { looks.first { $0.id == id } }
    func looks(for storeId: String) -> [Look] { looks.filter { $0.store == storeId } }
    func color(_ id: String) -> ColorSwatch? { colors.first { $0.id == id } }
    func style(_ id: String) -> CatalogItem? { styles.first { $0.id == id } }
    func category(_ id: String) -> CatalogItem? { categories.first { $0.id == id } }
    func garment(for look: Look) -> Garment? { look.garment.flatMap { garments[$0] } }

    func formattedPrice(_ value: Double) -> String {
        value.formatted(.currency(code: currency).precision(.fractionLength(0)))
    }
}

extension Look {
    var imageURL: URL? { image.flatMap(URL.init(string:)) }
    var productURL: URL? { url.flatMap(URL.init(string:)) }

    var mainColor: Color { Catalog.shared.color(colors.first ?? "")?.color ?? Palette.sunk }
    var accentColor: Color { Catalog.shared.color(colors.dropFirst().first ?? "")?.color ?? Palette.ink }

    /// Bu parçanın hangi beden tablosunu kullandığı.
    enum SizeKind { case top, bottom, shoe, none }

    var sizeKind: SizeKind {
        guard let first = sizes.first else { return .none }
        if category == "shoes" { return .shoe }
        if Catalog.shared.sizes.top.contains(first) { return .top }
        return .bottom
    }
}
