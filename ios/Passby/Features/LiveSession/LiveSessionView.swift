import SwiftUI

/// "Vitrini Ele Geçir" sonrası: telefon vitrin ekranının kumandasına dönüşür.
struct LiveSessionView: View {
    let store: Store
    @Bindable var account: Account

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @Environment(DisplayLink.self) private var display
    @Environment(ProximityEngine.self) private var proximity

    var automaticScreen: LinkedScreen? = nil

    enum Phase { case connecting, live }

    @State private var phase: Phase = .connecting
    @State private var payload: TakeoverPayload?
    @State private var sessionId: String?
    @State private var looks: [RankedLook] = []
    @State private var index = 0
    @State private var tryOn = false
    @State private var triedOn: Set<String> = []
    @State private var viewed: Set<String> = []
    @State private var deliveredToDisplay = false
    @State private var verifiedByBluetooth = false
    @State private var game = WheelGame()
    @State private var wonCoupon: Coupon?
    @State private var showShared = false
    @State private var startedAt = Date()

    private var catalog: Catalog { .shared }
    private var currentLook: Look? {
        guard looks.indices.contains(index) else { return nil }
        return catalog.look(looks[index].id)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            switch phase {
            case .connecting:
                HandshakeView(store: store, level: account.shareLevel)
                    .transition(.opacity)
            case .live:
                liveContent
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .pbScreenBackground()
        .animation(.spring(duration: 0.5), value: phase)
        .task { await connect() }
        .onDisappear { display.stopCamera() }
        .onChange(of: scenePhase) {
            if scenePhase == .background {
                display.stopCamera()
                send("mirror.off")
            }
        }
        .alert("Telefon kamerası", isPresented: Binding(
            get: { display.cameraError != nil },
            set: { if !$0 { display.cameraError = nil } }
        )) { Button("Tamam") { display.cameraError = nil } }
        message: { Text(display.cameraError ?? "") }
        .sensoryFeedback(.success, trigger: phase == .live)
    }

    // MARK: Üst çubuk

    private var topBar: some View {
        HStack(spacing: 12) {
            IconButton(systemName: "xmark") { end() }
                .accessibilityLabel(Text("Oturumu bitir"))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: store.name)
                    .font(.pbHeadline)
                    .foregroundStyle(Palette.ink)
                Text(phase == .live
                     ? (deliveredToDisplay ? (verifiedByBluetooth ? "Bluetooth ile doğrulandı · ekrana bağlısın" : "Vitrin ekranına bağlısın") : "Önizleme modu (vitrin çevrimdışı)")
                     : "Bağlanıyor…")
                    .font(.pbCaption)
                    .foregroundStyle(Palette.inkSoft)
            }
            Spacer()
            if phase == .live {
                HStack(spacing: 6) {
                    PulsingDot(color: .white, size: 6)
                    Text("CANLI")
                        .font(.pbOverline)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let elapsed = Int(context.date.timeIntervalSince(startedAt))
                        Text(verbatim: String(format: "%d:%02d", elapsed / 60, elapsed % 60))
                            .font(.pbNumber(12, weight: .bold))
                            .monospacedDigit()
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(deliveredToDisplay ? Palette.mint : Palette.sun))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    // MARK: Canlı içerik

    private var liveContent: some View {
        ScrollView {
            VStack(spacing: 18) {
                DisplayMirror(store: store, greeting: greeting, look: currentLook, tryOn: tryOn,
                              heightCm: account.style?.heightCm ?? 172, game: game, coupon: wonCoupon)

                if game.phase == .idle || game.phase == .done {
                    lookCard
                }
                if deliveredToDisplay, let sessionId {
                    MirrorCard(sessionId: sessionId, storeId: store.id)
                }
                gameCard
                sharedDataCard
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Oturumu bitir", action: end)
                .buttonStyle(.pb(.outline))
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
                .background(Palette.canvas)
        }
    }

    private var greeting: String {
        if let name = payload?.profile.firstName {
            return String(localized: "Merhaba \(name)")
        }
        return String(localized: "Merhaba!")
    }

    private var lookCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let look = currentLook, let ranked = looks[safe: index] {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Senin için seçildi · \(index + 1)/\(looks.count)")
                            .font(.pbOverline)
                            .textCase(.uppercase)
                            .foregroundStyle(Palette.primaryDeep)
                        Text(verbatim: look.name.text)
                            .font(.pbTitle3)
                            .foregroundStyle(Palette.ink)
                        Text(verbatim: catalog.formattedPrice(look.price))
                            .font(.pbNumber(17, weight: .bold))
                            .foregroundStyle(Palette.inkSoft)
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        SaveButton(isSaved: account.isSaved(look.id)) { session.toggleSaved(look) }
                        IconButton(systemName: "chevron.left") { move(-1) }
                            .disabled(looks.count < 2)
                        IconButton(systemName: "chevron.right") { move(1) }
                            .disabled(looks.count < 2)
                    }
                }
                if !ranked.reasons.isEmpty {
                    FlowLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(ranked.reasons.prefix(3), id: \.self) { reason in
                            Tag(verbatim: Recommender.describe(reason), systemImage: "checkmark", tint: Palette.mint, fill: Palette.mintSoft)
                        }
                    }
                }
                Button {
                    toggleTryOn()
                } label: {
                    Label(tryOn ? "Denemeyi kapat" : (look.imageURL != nil ? "Ön kamerayla üzerimde dene" : "Üzerimde dene"),
                          systemImage: tryOn ? "xmark" : "person.crop.rectangle")
                }
                .buttonStyle(.pb(tryOn ? .outline : .secondary))
                if let url = look.productURL, let store = catalog.store(look.store) {
                    Link(destination: url) {
                        Label("\(store.name) sitesinde gör", systemImage: "arrow.up.right.square")
                            .font(.system(.footnote, weight: .bold))
                            .foregroundStyle(Palette.inkSoft)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .pbCard()
    }

    @ViewBuilder private var gameCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch game.phase {
            case .idle:
                HStack(spacing: 14) {
                    IconTile(systemName: "gift.fill", tint: Palette.ink, background: Palette.sun, size: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Oyna & kazan")
                            .font(.pbHeadline)
                            .foregroundStyle(Palette.ink)
                        Text("Çark vitrinde döner; doğru anda durdur, kodu kap.")
                            .font(.pbFootnote)
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                Button("Çarkı çevir", action: spin)
                    .buttonStyle(.pb(.primary))
            case .spinning:
                Text("Vitrine bak! Çark dönüyor…")
                    .font(.pbHeadline)
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity)
                Button(action: stop) {
                    Text("DUR!")
                        .font(.pbDisplay(34))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 150, height: 150)
                        .background(Circle().fill(Palette.sun))
                        .overlay(Circle().strokeBorder(Palette.ink, lineWidth: 3))
                        .shadow(color: Palette.sun.opacity(0.6), radius: 20, y: 8)
                }
                .buttonStyle(PressScaleStyle())
                .frame(maxWidth: .infinity)
                .sensoryFeedback(.impact(weight: .heavy), trigger: game.phase)
            case .stopping:
                HStack {
                    ProgressView().tint(Palette.primary)
                    Text("Çark yavaşlıyor…")
                        .font(.pbHeadline)
                        .foregroundStyle(Palette.ink)
                }
                .frame(maxWidth: .infinity, minHeight: 60)
            case .done:
                if let coupon = wonCoupon {
                    HStack(spacing: 14) {
                        IconTile(systemName: "checkmark.seal.fill", tint: .white, background: Palette.mint, size: 48)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Kazandın: \(coupon.valueText)")
                                .font(.pbTitle3)
                                .foregroundStyle(Palette.ink)
                            Text("Kupon cüzdanına eklendi. QR kod vitrinde de görünüyor.")
                                .font(.pbFootnote)
                                .foregroundStyle(Palette.inkSoft)
                        }
                    }
                    HStack {
                        Text(verbatim: coupon.code)
                            .font(.system(.callout, design: .monospaced, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        CountdownText(target: coupon.expiresAt)
                            .font(.pbNumber(15, weight: .bold))
                            .foregroundStyle(Palette.berry)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.sunk))
                }
            }
        }
        .pbCard()
        .animation(.snappy, value: game.phase)
    }

    private var sharedDataCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.snappy) { showShared.toggle() }
            } label: {
                HStack(spacing: 12) {
                    IconTile(systemName: account.shareLevel.systemImage, tint: account.shareLevel.tint,
                             background: account.shareLevel.tint.opacity(0.14), size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bu vitrine ne gönderildi?")
                            .font(.pbHeadline)
                            .foregroundStyle(Palette.ink)
                        Text("Paylaşım seviyesi: \(Text(account.shareLevel.shortTitle))")
                            .font(.pbFootnote)
                            .foregroundStyle(Palette.inkSoft)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Palette.inkSoft)
                        .rotationEffect(.degrees(showShared ? 180 : 0))
                }
            }
            .buttonStyle(.plain)
            if showShared, let payload {
                SharedPayloadList(payload: payload)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .pbCard()
    }

    // MARK: Eylemler

    private func connect() async {
        var payload = TakeoverPayload(store: store, account: account)
        let started = Date()
        // Bluetooth'ta: vitrinle el sıkış (taze nonce → vitrinin imzası) ve onun sunucusuna bağlan.
        if let screen = automaticScreen {
            guard let url = screen.url, let proof = try? await proximity.scanner.requestProof(from: screen.id),
                  !Task.isCancelled, !account.incognito, account.automaticScreenID == screen.id,
                  proximity.nearbyStoreId == store.id, UIApplication.shared.applicationState == .active else {
                dismiss()
                return
            }
            display.serverURL = url
            payload.link = proof
        } else {
            if let url = proximity.screenURL(for: store.id) { display.serverURL = url }
            payload.link = await proximity.linkProof(for: store.id)
        }
        self.payload = payload
        do {
            let response = try await display.takeover(payload)
            sessionId = response.sessionId
            looks = response.looks
            deliveredToDisplay = true
            verifiedByBluetooth = response.verified == "bluetooth"
        } catch {
            looks = Recommender.rank(catalog.looks(for: store.id), payload: payload)
            deliveredToDisplay = false
        }
        if looks.isEmpty {
            looks = catalog.looks(for: store.id).map { RankedLook(id: $0.id, score: 0, reasons: []) }
        }
        // El sıkışma animasyonu en az 1.8 sn görünsün.
        let elapsed = Date().timeIntervalSince(started)
        if elapsed < 1.8 { try? await Task.sleep(for: .seconds(1.8 - elapsed)) }

        session.addReceipt(ShareReceipt(storeId: store.id, level: account.shareLevel,
                                        fields: payload.sharedFields, deliveredToDisplay: deliveredToDisplay))
        session.recordActivity(.takeover, store: store.id, points: 50)
        startedAt = .now
        phase = .live
        recordView()
    }

    /// Denenen her ürün bir ilgi sinyalidir; puan oturumda yalnızca ilk denemede verilir.
    private func recordTryOn() {
        guard let look = currentLook, !triedOn.contains(look.id) else { return }
        session.recordActivity(.tryOn, store: store.id, look: look.id, points: triedOn.isEmpty ? 20 : 0)
        triedOn.insert(look.id)
    }

    /// Vitrinde gösterilen her ürün, oturum başına bir kez ilgi sinyali olarak kaydedilir.
    private func recordView() {
        guard let look = currentLook, !viewed.contains(look.id) else { return }
        viewed.insert(look.id)
        session.recordActivity(.viewed, store: store.id, look: look.id)
    }

    private func move(_ delta: Int) {
        guard !looks.isEmpty else { return }
        withAnimation(.spring(duration: 0.4)) {
            index = (index + delta + looks.count) % looks.count
        }
        tryOn = false
        send(delta > 0 ? "next" : "prev")
        recordView()
        if tryOn { recordTryOn() }
    }

    private func toggleTryOn() {
        withAnimation(.spring(duration: 0.45)) { tryOn.toggle() }
        if tryOn { recordTryOn() }
        if deliveredToDisplay, let sessionId, currentLook?.imageURL != nil {
            let options = tryOn ? ["camera": "phone"] : [:]
            Task {
                let response = try? await display.send("tryon", sessionId: sessionId, args: options)
                tryOn = response?.tryOn ?? false
            }
        } else {
            send("tryon")
        }
    }

    private func spin() {
        tryOn = false
        game.start()
        send("spin")
    }

    private func stop() {
        let frozen = game.freeze()
        Task {
            var prizeIndex: Int
            var coupon: Coupon
            if deliveredToDisplay, let sessionId,
               let response = try? await display.send("stop", sessionId: sessionId),
               let dto = response.coupon, let remoteIndex = response.prizeIndex {
                prizeIndex = remoteIndex
                coupon = Coupon(code: dto.code, storeId: dto.storeId, kind: dto.kind, value: dto.value,
                                source: .game, expiresAt: Date(timeIntervalSince1970: dto.expiresAtMs / 1000))
            } else {
                let draw = Recommender.drawPrize()
                prizeIndex = draw.index
                let minutes = Double(catalog.couponMinutes["game"] ?? 180)
                coupon = Coupon(code: CouponCode.make(storeId: store.id), storeId: store.id, kind: draw.prize.kind,
                                value: draw.prize.value, source: .game, expiresAt: .now.addingTimeInterval(minutes * 60))
            }
            await game.land(on: prizeIndex, from: frozen)
            session.addCoupon(coupon)
            session.recordActivity(.gameWin, store: store.id, points: 100)
            wonCoupon = coupon
            game.phase = .done
        }
    }

    private func end() {
        send("end")
        dismiss()
    }

    private func send(_ action: String) {
        guard deliveredToDisplay, let sessionId, action != "stop" else { return }
        Task { _ = try? await display.send(action, sessionId: sessionId) }
    }
}

// MARK: - Çark durumu

@Observable
final class WheelGame {
    enum Phase { case idle, spinning, stopping, done }

    var phase: Phase = .idle
    /// Durağan çark açısı (derece).
    var angle: Double = 0
    /// Serbest dönüşün başladığı an.
    var spinStart: Date?
    static let degreesPerSecond: Double = 420

    func currentAngle(at date: Date) -> Double {
        guard let spinStart else { return angle }
        return angle + date.timeIntervalSince(spinStart) * Self.degreesPerSecond
    }

    func start() {
        phase = .spinning
        spinStart = .now
    }

    /// Serbest dönüşü o anki açıda dondurur.
    func freeze() -> Double {
        let current = currentAngle(at: .now)
        angle = current
        spinStart = nil
        phase = .stopping
        return current
    }

    /// Çarkı verilen dilimin üstteki işaretçinin altına gelecek şekilde yavaşlatır.
    func land(on prizeIndex: Int, from current: Double, settleTime: Double = 2.7) async {
        let count = Double(Catalog.shared.prizes.count)
        let segment = 360 / count
        let segmentCenter = Double(prizeIndex) * segment + segment / 2
        var target = -segmentCenter
        while target < current + 720 { target += 360 }
        withAnimation(.timingCurve(0.3, 0.45, 0.35, 1, duration: 2.6)) { angle = target }
        try? await Task.sleep(for: .seconds(settleTime))
    }
}

// MARK: - Yardımcılar

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

extension Coupon {
    /// "%15" / "15%" ya da "Ücretsiz kargo"
    var valueText: String {
        kindRaw == "shipping" ? String(localized: "Ücretsiz kargo") : String(localized: "%\(value)")
    }
}

/// Vitrine gönderilen alanların okunabilir listesi.
struct SharedPayloadList: View {
    let payload: TakeoverPayload

    var body: some View {
        let profile = payload.profile
        let catalog = Catalog.shared
        VStack(alignment: .leading, spacing: 10) {
            if let name = profile.firstName {
                row("Ad", Text(verbatim: name))
            }
            row("Kalıp", Text(FitPreference(rawValue: profile.fit)?.title ?? "—"))
            row("Bedenler", Text(verbatim: "\(profile.sizes.top) · \(profile.sizes.bottom) · \(profile.sizes.shoe)"))
            row("Boy", Text(verbatim: "\(profile.heightCm) cm"))
            row("Stiller", Text(verbatim: profile.styles.isEmpty ? "—" : profile.styles.compactMap { catalog.style($0)?.name }.joined(separator: ", ")))
            HStack(alignment: .center) {
                Text("Renkler")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                    .frame(width: 110, alignment: .leading)
                if profile.colors.isEmpty {
                    Text(verbatim: "—").font(.pbFootnote)
                } else {
                    HStack(spacing: 4) {
                        ForEach(profile.colors, id: \.self) { id in
                            Circle().fill(catalog.color(id)?.color ?? .gray).frame(width: 14, height: 14)
                                .overlay(Circle().strokeBorder(Palette.ink.opacity(0.1)))
                        }
                    }
                }
            }
            if let history = profile.purchasedLookIds {
                row("Alışveriş geçmişi", Text("\(history.count) ürün"))
            }
            Divider().overlay(Palette.line)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "nosign")
                    .foregroundStyle(Palette.inkSoft)
                Text(profile.firstName == nil
                     ? "Gönderilmedi: ad, e-posta, alışveriş geçmişi, konum"
                     : "Gönderilmedi: e-posta, konum geçmişi")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
            }
        }
    }

    private func row(_ label: LocalizedStringKey, _ value: Text) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.pbFootnote)
                .foregroundStyle(Palette.inkSoft)
                .frame(width: 110, alignment: .leading)
            value
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(Palette.ink)
            Spacer(minLength: 0)
        }
    }
}

/// Bitiş tarihine kalan süre (SS:DD:ss), her saniye güncellenir.
struct CountdownText: View {
    let target: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, Int(target.timeIntervalSince(context.date)))
            let days = remaining / 86_400
            Group {
                if days > 0 {
                    Text("\(days) gün \(remaining % 86_400 / 3600) sa")
                } else {
                    Text(verbatim: String(format: "%02d:%02d:%02d", remaining / 3600, remaining % 3600 / 60, remaining % 60))
                }
            }
            .monospacedDigit()
        }
    }
}
