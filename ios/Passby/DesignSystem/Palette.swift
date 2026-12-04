import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// Katalogdaki "#RRGGBB" biçimli renkleri çözer.
    init(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        self.init(hex: UInt32(cleaned, radix: 16) ?? 0)
    }
}

/// Passby renk sistemi — "editoryal perakende": nötr zemin, siyah kahraman alanlar, tek dikkat çekici vurgu
/// (Passby kırmızısı) ve canlı/ödül anları için volt. Perakende ve reklam uygulamalarının diliyle uyumlu.
enum Palette {
    // Zeminler
    static let canvas = Color(hex: 0xF5F5F7)
    static let surface = Color.white
    static let sunk = Color(hex: 0xEDEDF1)
    static let line = Color(hex: 0xE3E3E8)

    /// Kahraman kartlar, canlı oturum ve hikâyeler için koyu yüzey.
    static let night = Color(hex: 0x0E0E12)
    static let nightRaised = Color(hex: 0x1D1D24)

    // Marka
    static let primary = Color(hex: 0xFF3D2E)
    static let primaryDeep = Color(hex: 0xD92B1D)
    static let primarySoft = Color(hex: 0xFFE6E3)
    /// Canlı / ödül vurgusu — yalnızca koyu yüzeylerde ya da siyah metinle.
    static let volt = Color(hex: 0xD4FF3F)

    // Vurgular
    static let sun = Color(hex: 0xFFB800)
    static let sunSoft = Color(hex: 0xFFF3D1)
    /// Açık zemin üzerinde okunabilir koyu hardal (metin için).
    static let sunDeep = Color(hex: 0x8F6400)
    static let mint = Color(hex: 0x00B37A)
    static let mintSoft = Color(hex: 0xD7F5EA)
    static let berry = Color(hex: 0xFF2D6F)
    static let berrySoft = Color(hex: 0xFFE0EA)

    // Metin
    static let ink = Color(hex: 0x0E0E12)
    static let inkSoft = Color(hex: 0x5F5F6B)
    static let inkFaint = Color(hex: 0xA3A3AE)

    /// İmza gradyanı: kampanya ve kahraman alanlarında.
    static let signature = LinearGradient(
        colors: [Color(hex: 0xFF2E4D), Color(hex: 0xFF3D2E), Color(hex: 0xFF7A1F)],
        startPoint: .bottomLeading,
        endPoint: .topTrailing
    )

    static let shadow = Color.black.opacity(0.07)
}

extension Font {
    /// Kahraman başlıklar: SF Pro Expanded Black.
    static func pbDisplay(_ size: CGFloat, weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }

    static let pbTitle = Font.system(.title, weight: .heavy).width(.expanded)
    static let pbTitle2 = Font.system(.title2, weight: .heavy).width(.expanded)
    static let pbTitle3 = Font.system(.title3, weight: .bold).width(.expanded)
    static let pbHeadline = Font.system(.headline, weight: .semibold)
    static let pbBody = Font.system(.body)
    static let pbCallout = Font.system(.callout)
    static let pbFootnote = Font.system(.footnote)
    static let pbCaption = Font.system(.caption, weight: .semibold)
    /// Küçük, geniş, büyük harfli üst etiketler.
    static let pbOverline = Font.system(.caption2, weight: .heavy).width(.expanded)

    /// Sayılar, kupon oranları, sayaçlar: SF Pro Rounded.
    static func pbNumber(_ size: CGFloat, weight: Font.Weight = .black) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}
