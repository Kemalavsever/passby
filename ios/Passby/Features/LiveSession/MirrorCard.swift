import SwiftUI
import UIKit

/// Canlı Ayna kumandası: vitrinin kamerasını aç, marka kombinlerini (Koton kadın, Kiğılı erkek) üzerinde gör,
/// parça değiştir, fotoğrafını çek. Kamera görüntüsü vitrinde işlenir; telefona yalnızca istediğin fotoğraf gelir.
struct MirrorCard: View {
    let sessionId: String
    /// Mağaza bir marka mağazasıysa (Koton/Kiğılı) ayna o markayla açılır.
    var storeId: String?
    @Environment(DisplayLink.self) private var display

    @State private var state: MirrorState?
    @State private var brands: [MirrorBrand] = []
    @State private var selectedBrand: String?
    @State private var busy = false
    @State private var failed = false
    @State private var photo: MirrorPhoto?
    @State private var waitingPhoto = false

    private var isOn: Bool { state?.on == true }
    private var brandId: String? { state?.brandId ?? selectedBrand }
    private var combos: [MirrorCombo] { brands.first { $0.id == brandId }?.combos ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            brandPicker
            if isOn, let state {
                comboChips
                pieces(state)
                HStack {
                    Text("Kombin toplamı")
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Text(verbatim: Catalog.shared.formattedPrice(state.total))
                        .font(.pbNumber(22))
                        .foregroundStyle(.white)
                }
                Button(action: takePhoto) {
                    Label(waitingPhoto ? "Vitrine bak: 3… 2… 1…" : "Fotoğrafımı çek", systemImage: "camera.fill")
                }
                .buttonStyle(.pb(.volt))
                .disabled(waitingPhoto)
                Button("Aynayı kapat") { Task { await send("mirror.off") } }
                    .buttonStyle(.pb(.ghost, compact: true))
                    .frame(maxWidth: .infinity)
            } else {
                Label("Vitrinin kamerası seni yalnızca bu ekranda gösterir. Görüntü kaydedilmez; işleme vitrinde yapılır.", systemImage: "lock.fill")
                    .font(.pbFootnote)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
                Button { Task { await send("mirror.on", args: brandId.map { ["brand": $0] }) } } label: {
                    Label("Kamerayı aç, üzerimde gör", systemImage: "person.crop.rectangle.badge.plus")
                }
                .buttonStyle(.pb(.volt))
                .disabled(busy)
            }
            if failed {
                Text("Vitrine ulaşılamadı, tekrar dene.")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.primary)
            }
        }
        .padding(20)
        .background(Palette.night)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .task {
            brands = (try? await display.mirrorBrands()) ?? []
            selectedBrand = brands.first { $0.id == storeId }?.id ?? brands.first?.id
        }
        .sheet(item: $photo) { MirrorPhotoSheet(photo: $0) }
        .animation(.snappy, value: state)
        .sensoryFeedback(.success, trigger: photo?.id)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                PulsingDot(color: isOn ? Palette.primary : Palette.volt, size: 7, isPulsing: isOn)
                Text(isOn ? "Canlı ayna açık" : "Canlı ayna")
                    .font(.pbOverline)
                    .tracking(1.1)
                    .textCase(.uppercase)
                    .foregroundStyle(isOn ? Palette.primary : Palette.volt)
                Spacer()
                Text(verbatim: "\((state?.brand ?? brands.first { $0.id == brandId }?.name ?? "").uppercased()) × PASSBY")
                    .font(.system(size: 10, weight: .black).width(.expanded))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Text(isOn ? (state?.title?.text ?? "") : String(localized: "Kombini vitrinde üzerinde gör"))
                .font(.pbTitle2)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Kadın (Koton) / Erkek (Kiğılı)
    private var brandPicker: some View {
        HStack(spacing: 6) {
            ForEach(brands) { brand in
                let selected = brand.id == brandId
                Button {
                    selectedBrand = brand.id
                    if isOn { Task { await send("mirror.brand", args: ["brand": brand.id]) } }
                } label: {
                    VStack(spacing: 1) {
                        Text(verbatim: brand.gender.text)
                            .font(.system(.subheadline, weight: .heavy))
                        Text(verbatim: brand.name)
                            .font(.system(size: 11, weight: .semibold))
                            .opacity(0.7)
                    }
                    .foregroundStyle(selected ? Palette.night : .white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected ? .white : .white.opacity(0.1)))
                }
                .buttonStyle(PressScaleStyle())
            }
        }
    }

    private var comboChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(combos) { combo in
                    let selected = combo.id == state?.comboId
                    Button { Task { await send("mirror.combo", args: ["comboId": combo.id, "brand": brandId ?? ""]) } } label: {
                        Text(verbatim: combo.title.text)
                            .font(.system(.footnote, weight: .bold))
                            .foregroundStyle(selected ? Palette.night : .white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(selected ? Palette.volt : .white.opacity(0.12)))
                    }
                    .buttonStyle(PressScaleStyle())
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func pieces(_ state: MirrorState) -> some View {
        VStack(spacing: 8) {
            ForEach(state.pieces, id: \.slot) { piece in
                HStack(spacing: 12) {
                    AsyncImage(url: URL(string: piece.item.thumb)) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.white.opacity(0.08)
                    }
                    .frame(width: 46, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: piece.label.text.uppercased())
                            .font(.system(size: 10, weight: .heavy).width(.expanded))
                            .foregroundStyle(piece.render ? Palette.volt : .white.opacity(0.5))
                        Text(verbatim: piece.item.title)
                            .font(.system(.caption, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        Text(verbatim: Catalog.shared.formattedPrice(piece.item.price))
                            .font(.pbNumber(13, weight: .bold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Spacer(minLength: 4)
                    Button { Task { await send("mirror.swap", args: ["slot": piece.slot]) } } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(.white.opacity(0.12)))
                    }
                    .accessibilityLabel(Text("Başka bir \(piece.label.text) dene"))
                }
            }
        }
    }

    // MARK: Eylemler

    private func send(_ action: String, args: [String: String]? = nil) async {
        busy = true
        defer { busy = false }
        do {
            let response = try await display.send(action, sessionId: sessionId, args: args)
            failed = !response.ok
            if let mirror = response.mirror { state = mirror }
        } catch {
            failed = true
        }
    }

    private func takePhoto() {
        let rev = state?.snapshotRev ?? 0
        waitingPhoto = true
        Task {
            await send("mirror.snapshot")
            if let data = await display.snapshot(sessionId: sessionId, after: rev), let image = UIImage(data: data) {
                photo = MirrorPhoto(image: image, title: state?.title?.text ?? "", pieces: state?.pieces ?? [])
            }
            waitingPhoto = false
        }
    }
}

struct MirrorPhoto: Identifiable {
    let id = UUID()
    let image: UIImage
    let title: String
    let pieces: [MirrorPiece]
}

/// Vitrinden gelen fotoğraf + kombindeki ürünler (markanın sitesine bağlantılı).
struct MirrorPhotoSheet: View {
    let photo: MirrorPhoto
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Image(uiImage: photo.image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    ShareLink(item: Image(uiImage: photo.image), preview: SharePreview(Text(verbatim: photo.title), image: Image(uiImage: photo.image))) {
                        Label("Fotoğrafı kaydet / paylaş", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.pb(.signature))
                    SectionHeader(title: "Kombindeki ürünler", subtitle: "Dokun, markanın sitesinde aç.")
                    VStack(spacing: 0) {
                        ForEach(photo.pieces, id: \.slot) { piece in
                            Button {
                                if let url = URL(string: piece.item.url) { openURL(url) }
                            } label: {
                                HStack(spacing: 12) {
                                    AsyncImage(url: URL(string: piece.item.thumb)) { $0.resizable().scaledToFill() } placeholder: { Palette.sunk }
                                        .frame(width: 44, height: 58)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(verbatim: piece.label.text)
                                            .font(.pbCaption)
                                            .foregroundStyle(Palette.inkSoft)
                                        Text(verbatim: piece.item.title)
                                            .font(.system(.footnote, weight: .semibold))
                                            .foregroundStyle(Palette.ink)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }
                                    Spacer()
                                    Text(verbatim: Catalog.shared.formattedPrice(piece.item.price))
                                        .font(.pbNumber(14, weight: .bold))
                                        .foregroundStyle(Palette.ink)
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(Palette.inkFaint)
                                }
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .pbCard(padding: 12)
                }
                .padding(20)
            }
            .pbScreenBackground()
            .navigationTitle(Text("Aynadaki sen"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kapat") { dismiss() }
                        .foregroundStyle(Palette.ink)
                }
            }
        }
    }
}
