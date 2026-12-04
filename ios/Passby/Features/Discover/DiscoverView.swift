import SwiftUI

/// Ana ekran. Reklam formatları yukarıdan aşağıya:
/// vitrin hikâyeleri → canlı vitrin kartı → sponsorlu kampanyalar → "Senin için" poster akışı.
struct DiscoverView: View {
    @Bindable var account: Account
    var onTakeover: (Store) -> Void
    var onProfile: () -> Void
    var onWallet: () -> Void

    @Environment(AppSession.self) private var session
    @Environment(ProximityEngine.self) private var proximity
    @State private var showQR = false
    @State private var selectedOffer: Offer?
    @State private var storyStore: Store?
    @State private var seenStories: Set<String> = []

    private var catalog: Catalog { .shared }
    private var nearbyStore: Store? { proximity.nearbyStoreId.flatMap(catalog.store) }
    private var offers: [Offer] { OfferFeed.offers(for: account) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    stories
                    LiveWindowCard(account: account, nearbyStore: nearbyStore,
                                   distance: nearbyStore.map { distance(to: $0.id) } ?? 0,
                                   onTakeover: onTakeover, onQR: { showQR = true })
                    if proximity.source == .simulation {
                        StreetWalkCard()
                    }
                    campaigns
                    forYou
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .pbScreenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showQR) {
                QRConnectSheet { link in
                    guard case .screen(let storeId, _) = link, let store = catalog.store(storeId) else { return }
                    // Sayfa kapanırken tam ekran oturumu açmak için kısa bir bekleme.
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        onTakeover(store)
                    }
                }
            }
            .sheet(item: $selectedOffer) { offer in
                OfferDetailSheet(offer: offer, account: account)
            }
            .fullScreenCover(item: $storyStore) { store in
                StoryViewer(store: store, account: account)
                    .onAppear { seenStories.insert(store.id) }
            }
        }
    }

    // MARK: Başlık

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                PassbyWordmark(size: 24)
                Spacer()
                Button(action: onWallet) {
                    HStack(spacing: 5) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(Palette.volt)
                        Text(verbatim: account.points.formatted())
                            .font(.pbNumber(15, weight: .heavy))
                            .foregroundStyle(.white)
                            .contentTransition(.numericText(value: Double(account.points)))
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(Capsule().fill(Palette.night))
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(Text("Passby puan"))
                Button(action: onProfile) {
                    Text(verbatim: account.initials)
                        .font(.system(size: 14, weight: .black).width(.expanded))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Palette.surface))
                        .overlay(Circle().strokeBorder(Palette.line))
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(Text("Profil"))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Merhaba, \(account.firstName)")
                    .font(.pbTitle)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("\(catalog.street.name.text) · \(catalog.stores.count) vitrin yayında")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
            }
        }
    }

    // MARK: Hikâyeler

    private var stories: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(catalog.stores) { store in
                    Button { storyStore = store } label: {
                        VStack(spacing: 6) {
                            StoryAvatar(store: store, seen: seenStories.contains(store.id), size: 66)
                            Text(verbatim: store.name)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                                .lineLimit(1)
                                .frame(width: 74)
                        }
                    }
                    .buttonStyle(PressScaleStyle())
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    // MARK: Sponsorlu kampanyalar

    private var campaigns: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Öne çıkan kampanyalar")
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(catalog.stores) { store in
                        Button { storyStore = store } label: {
                            CampaignCard(store: store)
                        }
                        .buttonStyle(PressScaleStyle())
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollClipDisabled()
        }
    }

    // MARK: Senin için

    @ViewBuilder private var forYou: some View {
        let offers = offers
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Senin için",
                          subtitle: account.personalizedOffers
                              ? "Tarzına ve vitrinlerdeki etkinliğine göre seçildi."
                              : "Tarzına göre seçildi. Profil → Reklam tercihleri'nden etkinliğine göre de kişiselleştirebilirsin.")
            if offers.isEmpty {
                EmptyState(systemImage: "sparkles", title: "Henüz öneri yok",
                           message: "Tarzım bölümünü doldurdukça burada sana uygun teklifler belirir.")
                    .pbCard()
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 18) {
                    ForEach(offers) { offer in
                        OfferCard(offer: offer, isSaved: account.isSaved(offer.id)) {
                            selectedOffer = offer
                        } onSave: {
                            session.toggleSaved(offer.look)
                        }
                    }
                }
            }
        }
    }

    private func distance(to storeId: String) -> Double {
        proximity.signals.first { $0.id == storeId }?.distance ?? 0
    }
}

// MARK: - Canlı vitrin kartı

/// Koyu kahraman kart: aranıyor → "şu an önündesin" → görünmez mod.
struct LiveWindowCard: View {
    @Bindable var account: Account
    let nearbyStore: Store?
    let distance: Double
    var onTakeover: (Store) -> Void
    var onQR: () -> Void

    @Environment(AppSession.self) private var session
    @Environment(ProximityEngine.self) private var proximity

    var body: some View {
        Group {
            if account.incognito {
                incognito
            } else if let store = nearbyStore {
                near(store)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                searching
                    .transition(.opacity)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            ZStack(alignment: .topTrailing) {
                Palette.night
                PulseRings(color: Palette.volt.opacity(account.incognito ? 0 : 0.35))
                    .frame(width: 260, height: 260)
                    .offset(x: 90, y: -90)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 20, y: 10)
        .animation(.spring(duration: 0.45, bounce: 0.2), value: nearbyStore?.id)
        .animation(.snappy, value: account.incognito)
        .sensoryFeedback(.success, trigger: nearbyStore?.id)
    }

    private func overline(_ text: LocalizedStringKey, color: Color = Palette.volt, pulsing: Bool = true) -> some View {
        HStack(spacing: 6) {
            PulsingDot(color: color, size: 7, isPulsing: pulsing)
            Text(text)
                .font(.pbOverline)
                .tracking(1.1)
                .textCase(.uppercase)
                .foregroundStyle(color)
        }
    }

    private var sourceTag: some View {
        Text(proximity.source == .simulation ? "Demo" : "Bluetooth")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white.opacity(0.8))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(.white.opacity(0.12)))
    }

    private var searching: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                overline("Canlı tarama")
                Spacer()
                sourceTag
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Yakındaki vitrinler aranıyor")
                    .font(.pbTitle2)
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                if let closest = proximity.closestSignal, let store = Catalog.shared.store(closest.id) {
                    Text("En yakın: \(store.name) · \(Int(closest.distance.rounded())) m")
                        .font(.pbFootnote)
                        .foregroundStyle(.white.opacity(0.65))
                } else {
                    Text("Bir Passby vitrinine yaklaştığında burada belirir.")
                        .font(.pbFootnote)
                        .foregroundStyle(.white.opacity(0.65))
                }
            }
            Button(action: onQR) {
                Label("QR ile bağlan", systemImage: "qrcode.viewfinder")
            }
            .buttonStyle(.pb(.ghost, compact: true))
        }
    }

    private func near(_ store: Store) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                overline("Şu an önündesin")
                Spacer()
                Text(verbatim: "\(Int(distance.rounded())) m")
                    .font(.pbNumber(15, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            HStack(spacing: 12) {
                StoreBadge(store: store, size: 42)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: store.name)
                        .font(.pbTitle3)
                        .foregroundStyle(.white)
                    Text(verbatim: store.category.text)
                        .font(.pbFootnote)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            HStack(alignment: .center, spacing: 14) {
                Text(verbatim: store.percentText)
                    .font(.pbDisplay(64))
                    .foregroundStyle(Palette.volt)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                VStack(alignment: .leading, spacing: 2) {
                    Text("vitrine özel indirim")
                        .font(.system(.subheadline, weight: .bold))
                        .foregroundStyle(.white)
                    Text("Ekrana bağlan, kodun QR olarak düşsün.")
                        .font(.pbFootnote)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button { onTakeover(store) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "wave.3.forward")
                    Text("Vitrini Ele Geçir")
                }
            }
            .buttonStyle(.pb(.volt))
            Button(action: onQR) {
                Label("Ekrandaki QR ile bağlan", systemImage: "qrcode.viewfinder")
                    .font(.system(.footnote, weight: .bold))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var incognito: some View {
        VStack(alignment: .leading, spacing: 14) {
            overline("Görünmez mod", color: .white.opacity(0.6), pulsing: false)
            Text("Vitrinler seni fark etmiyor, hiçbir veri gönderilmiyor.")
                .font(.pbTitle3)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Button("Görünür ol") {
                account.incognito = false
                session.logConsent(.incognito, "off")
            }
            .buttonStyle(.pb(.volt, compact: true))
        }
    }
}

// MARK: - Hikâye avatarı ve kampanya kartı

struct StoryAvatar: View {
    let store: Store
    var seen = false
    var size: CGFloat = 66

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(
                    seen ? AnyShapeStyle(Palette.line)
                         : AnyShapeStyle(AngularGradient(colors: [Palette.primary, Color(hex: 0xFF7A1F), Palette.berry, Palette.primary], center: .center)),
                    lineWidth: 3
                )
            Circle()
                .fill(store.accentColor)
                .padding(5)
            Text(verbatim: store.monogram)
                .font(.system(size: size * 0.34, weight: .black).width(.expanded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

struct CampaignCard: View {
    let store: Store
    private var look: Look? { Catalog.shared.looks(for: store.id).first }

    var body: some View {
        ZStack(alignment: .topLeading) {
            store.accentColor
                .overlay(LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing))
            if let look {
                LookArt(look: look)
                    .frame(width: 150, height: 150)
                    .rotationEffect(.degrees(-8))
                    .offset(x: 170, y: 34)
                    .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Sponsorlu")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(.white.opacity(0.2)))
                Spacer(minLength: 0)
                Text(verbatim: store.name.uppercased())
                    .font(.pbOverline)
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.8))
                Text(verbatim: store.offer.text.text)
                    .font(.pbTitle3)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .frame(width: 170, alignment: .leading)
                HStack(spacing: 6) {
                    Image(systemName: "play.fill")
                    Text("Hikâyeyi izle")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Palette.night)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(.white))
            }
            .padding(16)
        }
        .frame(width: 300, height: 196)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
