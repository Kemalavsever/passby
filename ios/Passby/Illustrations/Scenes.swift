import SwiftUI

// Tanıtım sahneleri: reklam afişi dilinde, ürün ve arayüz parçalarından kurulu kompozisyonlar.
// Her sahne 320x300'lük sabit bir tuvalde çizilir ve bulunduğu alana orantılı ölçeklenir.

struct FixedCanvas<Content: View>: View {
    var size = CGSize(width: 320, height: 300)
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / size.width, geo.size.height / size.height)
            content
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(size, contentMode: .fit)
    }
}

// MARK: - Yapı taşları

/// Küçük "● CANLI" etiketi.
struct LiveBadge: View {
    var tint: Color = Palette.primary

    var body: some View {
        HStack(spacing: 5) {
            PulsingDot(color: .white, size: 5)
            Text("CANLI")
                .font(.system(size: 9, weight: .black).width(.expanded))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(tint))
    }
}

/// Sahnelerde kullanılan küçük anahtar çizimi.
private struct MiniToggle: View {
    let isOn: Bool

    var body: some View {
        Capsule()
            .fill(isOn ? Palette.mint : Palette.sunk)
            .frame(width: 34, height: 20)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle().fill(.white).frame(width: 16, height: 16).padding(2)
                    .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
            }
    }
}

/// Dışa doğru yayılan sinyal halkaları.
struct PulseRings: View {
    var color: Color = Palette.primary
    var count = 3

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<count, id: \.self) { i in
                    let phase = (t / 2.4 + Double(i) / Double(count)).truncatingRemainder(dividingBy: 1)
                    Circle()
                        .stroke(color, lineWidth: 2)
                        .scaleEffect(0.3 + phase * 0.7)
                        .opacity(1 - phase)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Sahne 1: Vitrin seni tanır

struct LiveWindowScene: View {
    private let look = Catalog.shared.look("kavak-02")
    private let store = Catalog.shared.store("kavak")

    var body: some View {
        FixedCanvas {
            ZStack(alignment: .topLeading) {
                // Vitrin ekranı
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Palette.night)
                    .frame(width: 270, height: 178)
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 4) {
                            LiveBadge()
                            Text(verbatim: (store?.name ?? "").uppercased())
                                .font(.system(size: 10, weight: .black).width(.expanded))
                                .tracking(1)
                                .foregroundStyle(Palette.volt)
                                .padding(.top, 8)
                            Text(verbatim: store?.percentText ?? "")
                                .font(.pbDisplay(64))
                                .foregroundStyle(.white)
                                .minimumScaleFactor(0.5)
                            Text("sana özel")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        .padding(16)
                    }
                    .overlay(alignment: .trailing) {
                        ZStack {
                            Circle().fill((store?.accentColor ?? Palette.primary).opacity(0.9)).frame(width: 128, height: 128)
                            if let look { LookArt(look: look).frame(width: 92, height: 92) }
                        }
                        .padding(.trailing, 14)
                    }
                    .offset(x: 25, y: 6)
                // Ayak
                Capsule().fill(Palette.night).frame(width: 70, height: 6).offset(x: 125, y: 196)

                // Telefon bildirimi
                HStack(spacing: 10) {
                    ZStack {
                        PulseRings(color: Palette.primary).frame(width: 56, height: 56)
                        PassbyMark(size: 30)
                    }
                    .frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Kavak Denim önündesin")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text("Bluetooth ile bulundu · 2 m")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white))
                .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
                .offset(x: 6, y: 218)
            }
            .frame(width: 320, height: 300, alignment: .topLeading)
        }
    }
}

// MARK: - Sahne 2: Teklifler seni bulsun (telefon + bilgisayar + cüzdan)

struct CrossDeviceScene: View {
    private let looks = ["kavak-02", "mono-02", "nordlys-01", "koza-04"].compactMap(Catalog.shared.look)

    var body: some View {
        FixedCanvas {
            ZStack(alignment: .topLeading) {
                // Bilgisayar
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Palette.night)
                        .frame(width: 210, height: 136)
                        .overlay(alignment: .topLeading) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Senin için")
                                    .font(.system(size: 11, weight: .heavy).width(.expanded))
                                    .foregroundStyle(.white)
                                HStack(spacing: 6) {
                                    ForEach(looks.prefix(3)) { look in
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(.white)
                                            .frame(width: 56, height: 80)
                                            .overlay(LookArt(look: look).padding(8))
                                    }
                                }
                            }
                            .padding(12)
                        }
                    UnevenRoundedRectangle(bottomLeadingRadius: 8, bottomTrailingRadius: 8)
                        .fill(Color(hex: 0xC9C9D1))
                        .frame(width: 240, height: 10)
                }
                .offset(x: 80, y: 10)

                // Telefon bildirimi
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        PassbyMark(size: 18)
                        Text(verbatim: "PASSBY")
                            .font(.system(size: 9, weight: .black).width(.expanded))
                            .foregroundStyle(Palette.inkSoft)
                        Spacer()
                        Text("şimdi")
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.inkFaint)
                    }
                    Text("Dün denediğin ceket %20 indirimde")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Kavak Denim · bugün 23:59'a kadar")
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.inkSoft)
                }
                .padding(12)
                .frame(width: 210)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white))
                .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
                .offset(x: 0, y: 132)

                // Kupon
                HStack(spacing: 0) {
                    Text(verbatim: "%20")
                        .font(.pbNumber(22))
                        .foregroundStyle(Palette.night)
                        .frame(width: 64, height: 58)
                        .background(Palette.volt)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cüzdanında")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.7))
                        Text(verbatim: "PB-KAV-7H2K")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    Spacer(minLength: 0)
                }
                .frame(width: 186, height: 58)
                .background(Palette.night)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.2), radius: 14, y: 8)
                .rotationEffect(.degrees(-4))
                .offset(x: 128, y: 230)
            }
            .frame(width: 320, height: 300, alignment: .topLeading)
        }
    }
}

// MARK: - Sahne 3: Kontrol sende

struct ControlScene: View {
    var body: some View {
        FixedCanvas {
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Palette.mint)
                        Text("Reklam tercihlerin")
                            .font(.system(size: 14, weight: .heavy).width(.expanded))
                            .foregroundStyle(Palette.ink)
                    }
                    row("Davranışa göre kişiselleştir", isOn: true)
                    row("Telefon bildirimleri", isOn: true)
                    row("Bilgisayarım", isOn: false)
                    HStack(spacing: 6) {
                        Text("Sıklık")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.inkSoft)
                        Spacer()
                        Text("Günde en fazla 3")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Palette.ink)
                    }
                }
                .padding(18)
                .frame(width: 250)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white))
                .shadow(color: .black.opacity(0.1), radius: 18, y: 8)
                .offset(x: 10, y: 14)

                HStack(spacing: 8) {
                    Image(systemName: "questionmark.circle.fill")
                        .foregroundStyle(Palette.volt)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Neden bunu görüyorum?")
                            .font(.system(size: 12, weight: .bold))
                        Text("Kavak vitrininde denedin · dün")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.night))
                .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
                .rotationEffect(.degrees(3))
                .offset(x: 96, y: 222)
            }
            .frame(width: 320, height: 300, alignment: .topLeading)
        }
    }

    private func row(_ title: LocalizedStringKey, isOn: Bool) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.ink)
            Spacer(minLength: 8)
            MiniToggle(isOn: isOn)
        }
    }
}

#Preview {
    ScrollView {
        LiveWindowScene().frame(height: 300)
        CrossDeviceScene().frame(height: 300)
        ControlScene().frame(height: 300)
    }
    .background(Palette.canvas)
}
