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
    @State private var selectedSlot: String?
    @State private var fitMessage: String?
    @State private var fitTask: Task<Void, Never>?
    @State private var fitResult = false
    @State private var provider = "local"

    private var providerName: String {
        switch provider {
        case "openai": "OpenAI"
        case "fashn": "FASHN"
        default: "Mac"
        }
    }

    private var fitNotice: String {
        switch provider {
        case "openai": "Tek kare ve ürün görseli OpenAI’a gönderilir. GPT Image 2.6 Flare orta kalitede bir sonuç üretir. API kullanımı ücretlidir."
        case "fashn": "Tek kare ve ürün görseli FASHN’a gönderilir. Her sonuç 1 kredi kullanır."
        default: "Fotoğrafın seçilen ürünle bu ağdaki Mac’te işlenir."
        }
    }

    private var isOn: Bool { state?.on == true }
    private var brandId: String? { state?.brandId ?? selectedBrand }
    private var combos: [MirrorCombo] { brands.first { $0.id == brandId }?.combos ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            brandPicker.disabled(waitingPhoto)
            if isOn, let state {
                comboChips.disabled(waitingPhoto)
                pieces(state).disabled(waitingPhoto)
                HStack {
                    Text("Kombin toplamı")
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Text(verbatim: Catalog.shared.formattedPrice(state.total))
                        .font(.pbNumber(22))
                        .foregroundStyle(.white)
                }
                let garments = state.pieces.filter { $0.render }
                if let item = garments.first(where: { $0.slot == selectedSlot }) ?? garments.first {
                    Picker("Denenecek ürün", selection: Binding(get: { item.slot }, set: { selectedSlot = $0 })) {
                        ForEach(garments, id: \.slot) { piece in
                            Text(verbatim: piece.item.title).tag(piece.slot)
                        }
                    }
                    .tint(.white)
                    .disabled(waitingPhoto)
                    Picker("Deneme motoru", selection: $provider) {
                        Text("Mac").tag("local")
                        Text("OpenAI Flare").tag("openai")
                        Text("FASHN").tag("fashn")
                    }
                    .pickerStyle(.segmented)
                    .environment(\.colorScheme, .dark)
                    .disabled(waitingPhoto)
                    .onChange(of: provider) { fitMessage = nil }
                    Text(verbatim: fitNotice + " Sonuç telefonda ve TV’de görünür.")
                        .font(.pbFootnote).foregroundStyle(.white.opacity(0.75))
                    if waitingPhoto && fitTask != nil {
                        ProgressView().tint(.white)
                        Button("Denemeyi iptal et", action: cancelFit).foregroundStyle(.white)
                    } else {
                        Button { startFit(item) } label: {
                            Label("Fotoğraf çek ve yapay zekâyla dene", systemImage: "sparkles")
                        }
                        .buttonStyle(.pb(.volt))
                        .disabled(waitingPhoto || busy)
                    }
                    if let fitMessage {
                        Text(verbatim: fitMessage).font(.pbFootnote).foregroundStyle(.white)
                    }
                }
                Button(action: takePhoto) {
                    Label(waitingPhoto && fitTask == nil ? "Vitrine bak: 3… 2… 1…" : "Normal fotoğraf çek", systemImage: "camera.fill")
                }
                .buttonStyle(.pb(.volt))
                .disabled(waitingPhoto)
                Button("Aynayı kapat") { cancelFit(); Task { await send("mirror.off") } }
                    .buttonStyle(.pb(.ghost, compact: true))
                    .frame(maxWidth: .infinity)
            } else {
                Label("Ön kamera görüntün Wi-Fi üzerinden Pi’ye ve eşleştirilen ekrana aktarılır. Telefonu dik tut.", systemImage: "lock.fill")
                    .font(.pbFootnote)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
                Button { Task { await send("mirror.on", args: brandId.map { ["brand": $0] }) } } label: {
                    Label("Ön kamerayı aç, üzerimde gör", systemImage: "person.crop.rectangle.badge.plus")
                }
                .buttonStyle(.pb(.volt))
                .disabled(busy)
            }
            if failed && display.cameraError == nil {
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
        .onChange(of: display.cameraActive) {
            if !display.cameraActive { state = nil }
        }
        .sheet(item: $photo, onDismiss: {
            if fitResult { cancelFit() }
        }) { MirrorPhotoSheet(photo: $0) }
        .onDisappear { fitTask?.cancel() }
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

    private func cancelFit() {
        guard fitTask != nil || fitResult else { return }
        fitTask?.cancel()
        fitTask = nil
        fitResult = false
        waitingPhoto = false
        fitMessage = nil
        Task { _ = try? await display.fitRequest(sessionId: sessionId, method: "DELETE") }
    }

    private func startFit(_ piece: MirrorPiece) {
        waitingPhoto = true
        fitMessage = "Kameraya bak. Fotoğraf 3 saniye içinde çekilecek."
        fitTask = Task {
            defer {
                if !Task.isCancelled {
                    waitingPhoto = false
                    fitTask = nil
                }
            }
            do {
                let (_, response) = try await display.fitRequest(sessionId: sessionId, method: "POST", itemId: piece.item.id, provider: provider)
                guard response.statusCode == 202 else {
                    switch response.statusCode {
                    case 403: fitMessage = "Bulut denemesi için vitrine Bluetooth ile yeniden bağlan."
                    case 501: fitMessage = "Pi’de \(providerName) API anahtarı eksik."
                    case 503: fitMessage = "Mac’te Ayna.command dosyasını açıp hazır olmasını bekle."
                    case 409: fitMessage = "Başka bir fotoğraf işleniyor. Biraz sonra tekrar dene."
                    default: fitMessage = "Kamera görüntüsünü ve seçtiğin ürünü kontrol et."
                    }
                    return
                }
                for _ in 0..<155 {
                    try await Task.sleep(for: .seconds(2))
                    let (data, reply) = try await display.fitRequest(sessionId: sessionId, method: "GET")
                    try Task.checkCancellation()
                    guard reply.statusCode == 200 else { throw URLError(.badServerResponse) }
                    if reply.mimeType == "image/jpeg", let image = UIImage(data: data) {
                        fitResult = true
                        fitMessage = nil
                        photo = MirrorPhoto(image: image, title: piece.item.title, pieces: [piece])
                        return
                    }
                    let status = try JSONDecoder().decode(FitStatus.self, from: data)
                    if status.state == "processing" {
                        fitMessage = "Fotoğrafın hazırlanıyor (\(providerName))…"
                    } else if status.state == "failed", let message = status.message {
                        fitMessage = message
                        return
                    } else if status.state != "countdown" {
                        throw URLError(.cannotDecodeContentData)
                    }
                }
                throw URLError(.timedOut)
            } catch {
                if !Task.isCancelled { fitMessage = provider != "local" ? "\(providerName) denemesi tamamlanamadı. İnterneti, API anahtarını ve krediyi kontrol et." : "Deneme tamamlanamadı. Mac bağlantısını kontrol edip tekrar dene." }
            }
        }
    }

    private struct FitStatus: Decodable {
        let state: String?
        let message: String?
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
