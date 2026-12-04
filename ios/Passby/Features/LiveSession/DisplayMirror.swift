import SwiftUI

/// Vitrin ekranında o an ne gösterildiğinin telefondaki canlı önizlemesi.
/// Web vitrin ekranıyla (display/public) aynı durumları ve aynı çizimleri kullanır.
struct DisplayMirror: View {
    let store: Store
    let greeting: String
    let look: Look?
    let tryOn: Bool
    let heightCm: Double
    let game: WheelGame
    let coupon: Coupon?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Palette.canvas)
                screen
                    .padding(14)
            }
            .aspectRatio(16 / 10, contentMode: .fit)
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.ink, lineWidth: 3))
            .overlay(alignment: .top) {
                HStack {
                    Text(verbatim: store.name.uppercased())
                        .font(.system(size: 9, weight: .black).width(.expanded))
                        .foregroundStyle(store.accentColor)
                    Spacer()
                    PassbyWordmark(size: 10)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
            .shadow(color: Palette.shadow, radius: 16, y: 8)
            .animation(.spring(duration: 0.5), value: stateKey)

            Label("Vitrin ekranında şu an", systemImage: "eye")
                .font(.pbCaption)
                .foregroundStyle(Palette.inkSoft)
                .padding(.leading, 6)
        }
    }

    private var stateKey: String {
        "\(look?.id ?? "")-\(tryOn)-\(game.phase)-\(coupon?.code ?? "")"
    }

    @ViewBuilder private var screen: some View {
        switch game.phase {
        case .spinning, .stopping:
            VStack(spacing: 6) {
                Text("Çarkı durdur!")
                    .font(.system(size: 13, weight: .black).width(.expanded))
                    .foregroundStyle(Palette.ink)
                WheelView(game: game)
            }
            .padding(.top, 14)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
        case .done where coupon != nil:
            couponScreen(coupon!)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
        default:
            if tryOn {
                tryOnScreen
                    .transition(.opacity)
            } else {
                lookScreen
                    .transition(.opacity)
            }
        }
    }

    private var lookScreen: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: greeting)
                    .font(.system(size: 20, weight: .black).width(.expanded))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let look {
                    Text(verbatim: look.name.text)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.inkSoft)
                    Text(verbatim: Catalog.shared.formattedPrice(look.price))
                        .font(.pbNumber(14, weight: .bold))
                        .foregroundStyle(Palette.primaryDeep)
                }
            }
            Spacer(minLength: 0)
            if let look {
                ZStack {
                    Circle().fill(Palette.primarySoft)
                    LookArt(look: look)
                        .padding(18)
                        .id(look.id)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .opacity))
                }
                .aspectRatio(1, contentMode: .fit)
            }
        }
        .padding(.top, 12)
    }

    private var tryOnScreen: some View {
        HStack(spacing: 10) {
            if let look, look.imageURL != nil {
                // Gerçek marka ürünü: vitrinde kamera aynasında kullanıcının üzerinde gösterilir.
                LookArt(look: look, fill: true)
                    .frame(width: 120)
                    .padding(.vertical, 10)
            } else {
                MannequinView(look: look, heightCm: heightCm)
                    .padding(.top, 10)
            }
            VStack(alignment: .leading, spacing: 6) {
                Tag(look?.imageURL != nil ? "Canlı ayna" : "Sanal deneme", systemImage: "person.crop.rectangle", tint: .white, fill: Palette.primary)
                if let look {
                    Text(verbatim: look.name.text)
                        .font(.system(size: 14, weight: .black).width(.expanded))
                        .foregroundStyle(Palette.ink)
                }
                Text(look?.imageURL != nil ? "Vitrin kamerasında üzerinde" : "Ölçülerine göre")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.inkSoft)
            }
            Spacer(minLength: 0)
        }
    }

    private func couponScreen(_ coupon: Coupon) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Kazandın")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.inkSoft)
                Text(verbatim: coupon.valueText)
                    .font(.system(size: 34, weight: .black).width(.expanded))
                    .foregroundStyle(Palette.primary)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text(verbatim: coupon.code)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Palette.ink)
            }
            Spacer(minLength: 0)
            QRCodeView(text: coupon.qrPayload)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Palette.surface))
        }
        .padding(.top, 12)
    }
}

/// Ödül çarkı. Dönerken TimelineView ile her karede, dururken animasyonlu açıyla çizilir.
struct WheelView: View {
    let game: WheelGame

    var body: some View {
        ZStack(alignment: .top) {
            if game.spinStart != nil {
                TimelineView(.animation) { context in
                    WheelFace().rotationEffect(.degrees(game.currentAngle(at: context.date)))
                }
            } else {
                WheelFace().rotationEffect(.degrees(game.angle))
            }
            // İşaretçi
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 18))
                .foregroundStyle(Palette.ink)
                .offset(y: -8)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

struct WheelFace: View {
    private let prizes = Catalog.shared.prizes
    private let colors: [Color] = [Palette.primary, Palette.sun, Palette.surface]

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let segment = 360 / Double(prizes.count)
            ZStack {
                ForEach(Array(prizes.enumerated()), id: \.offset) { index, prize in
                    let start = Double(index) * segment - 90
                    Path { p in
                        p.move(to: center)
                        p.addArc(center: center, radius: radius, startAngle: .degrees(start),
                                 endAngle: .degrees(start + segment), clockwise: false)
                        p.closeSubpath()
                    }
                    .fill(colors[index % colors.count])
                    let mid = (start + segment / 2) * .pi / 180
                    Text(verbatim: prize.label.text)
                        .font(.system(size: max(8, size * 0.075), weight: .black).width(.expanded))
                        .foregroundStyle(index % colors.count == 0 ? .white : Palette.ink)
                        .rotationEffect(.degrees(start + segment / 2 + 90))
                        .position(x: center.x + radius * 0.64 * cos(mid), y: center.y + radius * 0.64 * sin(mid))
                }
                Circle().strokeBorder(Palette.ink, lineWidth: 2.5).frame(width: size, height: size)
                Circle().fill(Palette.ink).frame(width: size * 0.12, height: size * 0.12)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Telefon ↔ vitrin el sıkışma animasyonu.
struct HandshakeView: View {
    let store: Store
    let level: ShareLevel

    var body: some View {
        VStack(spacing: 30) {
            Spacer()
            HStack(spacing: 0) {
                IconTile(systemName: "iphone", tint: Palette.primary, background: Palette.primarySoft, size: 76)
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    HStack(spacing: 10) {
                        ForEach(0..<5, id: \.self) { i in
                            let phase = (sin(t * 5 - Double(i) * 0.7) + 1) / 2
                            Circle()
                                .fill(Palette.primary)
                                .frame(width: 8, height: 8)
                                .scaleEffect(0.6 + phase * 0.6)
                                .opacity(0.3 + phase * 0.7)
                        }
                    }
                }
                .frame(width: 110)
                StoreBadge(store: store, size: 76)
            }
            VStack(spacing: 10) {
                Text("\(store.name) vitrinine bağlanılıyor…")
                    .font(.pbTitle3)
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                Text(level == .anonymous
                     ? "Anonim profilin gönderiliyor: beden, stil ve renkler. Adın paylaşılmaz."
                     : "Kişisel profilin gönderiliyor: adın, bedenin ve geçmiş alışverişlerin.")
                    .font(.pbCallout)
                    .foregroundStyle(Palette.inkSoft)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 32)
            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
