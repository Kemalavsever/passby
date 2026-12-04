import SwiftUI

// MARK: - SVG yol çözücü

/// Katalogdaki SVG yol verisini (M, L, H, V, Q, C, Z — mutlak komutlar) SwiftUI Path'e çevirir.
/// Aynı veri web vitrin ekranında doğrudan <path d="…"> olarak kullanılır.
struct SVGPathShape: Shape {
    private enum Command {
        case move(CGPoint), line(CGPoint), quad(CGPoint, CGPoint), cubic(CGPoint, CGPoint, CGPoint), close
    }

    private let commands: [Command]
    private let box: CGSize

    init(_ data: String, box: CGSize = CGSize(width: 100, height: 100)) {
        self.box = box
        self.commands = Self.parse(data)
    }

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / box.width
        let sy = rect.height / box.height
        func map(_ p: CGPoint) -> CGPoint { CGPoint(x: rect.minX + p.x * sx, y: rect.minY + p.y * sy) }
        var path = Path()
        for command in commands {
            switch command {
            case .move(let p): path.move(to: map(p))
            case .line(let p): path.addLine(to: map(p))
            case .quad(let c, let p): path.addQuadCurve(to: map(p), control: map(c))
            case .cubic(let c1, let c2, let p): path.addCurve(to: map(p), control1: map(c1), control2: map(c2))
            case .close: path.closeSubpath()
            }
        }
        return path
    }

    private static func parse(_ data: String) -> [Command] {
        // Harfleri ve sayıları ayrı jetonlara böl.
        var tokens: [String] = []
        var number = ""
        for ch in data {
            if ch.isLetter {
                if !number.isEmpty { tokens.append(number); number = "" }
                tokens.append(String(ch))
            } else if ch == " " || ch == "," {
                if !number.isEmpty { tokens.append(number); number = "" }
            } else if ch == "-" && !number.isEmpty {
                tokens.append(number)
                number = "-"
            } else {
                number.append(ch)
            }
        }
        if !number.isEmpty { tokens.append(number) }

        var result: [Command] = []
        var index = 0
        var current = CGPoint.zero
        var op = "M"

        func next() -> CGFloat {
            defer { index += 1 }
            return index < tokens.count ? CGFloat(Double(tokens[index]) ?? 0) : 0
        }
        func point() -> CGPoint { CGPoint(x: next(), y: next()) }

        while index < tokens.count {
            if let first = tokens[index].first, first.isLetter {
                op = tokens[index]
                index += 1
                if op == "Z" || op == "z" {
                    result.append(.close)
                    continue
                }
            }
            switch op {
            case "M":
                current = point()
                result.append(.move(current))
                op = "L" // M'den sonraki çiftler L sayılır
            case "L":
                current = point()
                result.append(.line(current))
            case "H":
                current = CGPoint(x: next(), y: current.y)
                result.append(.line(current))
            case "V":
                current = CGPoint(x: current.x, y: next())
                result.append(.line(current))
            case "Q":
                let c = point()
                current = point()
                result.append(.quad(c, current))
            case "C":
                let c1 = point()
                let c2 = point()
                current = point()
                result.append(.cubic(c1, c2, current))
            default:
                index += 1
            }
        }
        return result
    }
}

// MARK: - Kıyafet çizimi

struct GarmentView: View {
    let garment: Garment
    var fill: Color
    var accent: Color = Palette.ink
    var outline: Color = Palette.ink
    /// Ayakkabılar için yatay çevirme (sol ayak).
    var mirrored = false

    init(garment: Garment, fill: Color, accent: Color = Palette.ink, outline: Color = Palette.ink, mirrored: Bool = false) {
        self.garment = garment
        self.fill = fill
        self.accent = accent
        self.outline = outline
        self.mirrored = mirrored
    }

    /// Katalogdaki bir görünümü kendi renkleriyle çizer.
    init(look: Look) {
        self.init(
            garment: Catalog.shared.garment(for: look) ?? Catalog.shared.garments["tshirt"]!,
            fill: look.mainColor,
            accent: look.accentColor
        )
    }

    var body: some View {
        GeometryReader { geo in
            let w = min(geo.size.width, geo.size.height) * 0.02
            ZStack {
                SVGPathShape(garment.path).fill(fill)
                if let detail = garment.detail {
                    SVGPathShape(detail)
                        .stroke(accent.opacity(0.75), style: StrokeStyle(lineWidth: max(1, w * 0.9), lineCap: .round, lineJoin: .round))
                }
                SVGPathShape(garment.path)
                    .stroke(outline.opacity(0.9), style: StrokeStyle(lineWidth: max(1, w), lineCap: .round, lineJoin: .round))
            }
            .scaleEffect(x: mirrored ? -1 : 1, y: 1)
        }
    }
}

/// Bir ürünün görseli: gerçek marka ürünlerinde fotoğraf (markanın CDN'inden), diğerlerinde çizim.
struct LookArt: View {
    let look: Look
    /// true: alanı doldurur (kırpar); false: fotoğrafın tamamı görünür.
    var fill = false

    var body: some View {
        if let url = look.imageURL {
            AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: fill ? .fill : .fit)
                case .failure:
                    Image(systemName: "photo").font(.title2).foregroundStyle(Palette.inkFaint)
                default:
                    ProgressView().tint(Palette.inkFaint)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            GarmentView(look: look)
        }
    }
}

/// Bir görünümü köşeli, renkli bir karo içinde gösterir (listeler ve kartlar için).
struct LookThumbnail: View {
    let look: Look
    var size: CGFloat = 64

    var body: some View {
        Group {
            if look.imageURL != nil {
                LookArt(look: look, fill: true)
            } else {
                GarmentView(look: look).padding(size * 0.14)
            }
        }
        .frame(width: size, height: size)
        .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(Palette.sunk))
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

// MARK: - Manken (sanal deneme)

/// Vitrindeki sanal deneme simülasyonu: manken + seçilen kıyafet ilgili bölgeye giydirilir.
struct MannequinView: View {
    var look: Look?
    var skin: Color = Color(hex: 0xE9C3A2)
    /// Boy (cm) — mankenin dikey ölçeğini hafifçe değiştirir.
    var heightCm: Double = 172

    private var spec: MannequinSpec { Catalog.shared.mannequin }

    var body: some View {
        let box = CGSize(width: spec.box[0], height: spec.box[1])
        GeometryReader { geo in
            let scale = min(geo.size.width / box.width, geo.size.height / box.height)
            let heightFactor = 0.92 + (min(max(heightCm, 150), 200) - 150) / 50 * 0.12
            let size = CGSize(width: box.width * scale, height: box.height * scale * heightFactor)
            let sx = size.width / box.width
            let sy = size.height / box.height

            ZStack(alignment: .topLeading) {
                SVGPathShape(spec.body, box: box)
                    .fill(Palette.sunk)
                SVGPathShape(spec.body, box: box)
                    .stroke(Palette.ink.opacity(0.35), lineWidth: 1.2)
                Circle()
                    .fill(skin)
                    .overlay(Circle().stroke(Palette.ink.opacity(0.35), lineWidth: 1.2))
                    .frame(width: spec.head[2] * 2 * sx, height: spec.head[2] * 2 * sx)
                    .position(x: spec.head[0] * sx, y: spec.head[1] * sy)

                if let look, let garment = Catalog.shared.garment(for: look), let slot = spec.slots[garment.slot] {
                    let rect = CGRect(x: slot[0] * sx, y: slot[1] * sy, width: slot[2] * sx, height: slot[3] * sy)
                    if garment.slot == "feet" {
                        // İki ayakkabı yan yana
                        HStack(spacing: 0) {
                            GarmentView(garment: garment, fill: look.mainColor, accent: look.accentColor, mirrored: true)
                            GarmentView(garment: garment, fill: look.mainColor, accent: look.accentColor)
                        }
                        .frame(width: rect.width * 1.25, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .transition(.scale.combined(with: .opacity))
                    } else {
                        GarmentView(garment: garment, fill: look.mainColor, accent: look.accentColor)
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.spring(duration: 0.5), value: look?.id)
        }
        .aspectRatio(CGSize(width: spec.box[0], height: spec.box[1]), contentMode: .fit)
    }
}

#Preview {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))]) {
            ForEach(Catalog.shared.looks) { look in
                LookThumbnail(look: look, size: 80)
            }
        }
        HStack {
            MannequinView(look: Catalog.shared.look("mono-02")).frame(height: 240)
            MannequinView(look: Catalog.shared.look("koza-01")).frame(height: 240)
            MannequinView(look: Catalog.shared.look("lune-02")).frame(height: 240)
        }
    }
    .padding()
    .background(Palette.canvas)
}
