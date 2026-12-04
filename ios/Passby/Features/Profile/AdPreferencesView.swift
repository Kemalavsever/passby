import SwiftUI

extension AdFrequency {
    var title: LocalizedStringKey {
        switch self {
        case .rare: "Az"
        case .normal: "Normal"
        case .often: "Sık"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .rare: "Haftada en fazla 2 teklif bildirimi"
        case .normal: "Günde en fazla 3 teklif bildirimi"
        case .often: "Günde en fazla 8 teklif bildirimi"
        }
    }
}

/// Reklam tercihleri: kişiselleştirme izni, ilgi profili, kanallar ve sıklık.
/// Her değişiklik izin geçmişine yazılır.
struct AdPreferencesView: View {
    @Bindable var account: Account
    @Environment(AppSession.self) private var session
    @State private var confirmReset = false

    private var interests: InterestProfile { OfferFeed.interests(for: account) }

    private var sentLast24h: Int {
        account.events.filter { $0.kind == .offerNotified && $0.date.timeIntervalSinceNow > -24 * 3600 }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                section("Kişiselleştirme") {
                    ToggleRow(systemImage: "sparkles", title: "Davranışıma göre kişiselleştir",
                              message: "Vitrinlerde baktığın, denediğin, kaydettiğin ürünler ve önünde durduğun vitrinler “Senin için” akışını şekillendirir. Veriler cihazında kalır; 30 günden eski sinyaller kullanılmaz.",
                              isOn: $account.personalizedOffers)
                        .pbCard()
                }

                if account.personalizedOffers {
                    section("İlgi profilin", subtitle: "Son etkinliklerinden çıkarıldı; zamanla söner.") {
                        interestCard
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                section("Teklifleri nerede göreyim?") {
                    VStack(spacing: 14) {
                        ToggleRow(systemImage: "iphone", title: "Telefon bildirimleri",
                                  message: "Bir vitrinin önüne geldiğinde ve sana özel teklif çıktığında haber verir.",
                                  isOn: $account.offersOnPhone)
                        Divider().overlay(Palette.line)
                        ToggleRow(systemImage: "laptopcomputer", title: "Bilgisayarım (Passby Web)",
                                  message: "Bağladığın bilgisayarda teklif akışın ve tarayıcı bildirimleri.",
                                  isOn: $account.offersOnComputer)
                        Divider().overlay(Palette.line)
                        Label("Vitrin ekranları sana özel içeriği yalnızca sen “Vitrini Ele Geçir” dediğinde gösterir.", systemImage: "tv")
                            .font(.pbFootnote)
                            .foregroundStyle(Palette.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .pbCard()
                }

                section("Ne sıklıkla?") {
                    VStack(alignment: .leading, spacing: 12) {
                        SegmentedPills(options: AdFrequency.allCases.map { ($0, $0.title) }, selection: $account.adFrequency)
                        Text(account.adFrequency.detail)
                            .font(.system(.footnote, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                        Text("Son 24 saatte gönderilen: \(sentLast24h)")
                            .font(.pbCaption)
                            .foregroundStyle(Palette.inkSoft)
                    }
                    .pbCard()
                }

                Label("Passby verini satmaz, seni gizlice izlemez. Bu sayfadaki her değişiklik izin geçmişine yazılır.", systemImage: "hand.raised.fill")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            .padding(20)
            .animation(.snappy, value: account.personalizedOffers)
        }
        .pbScreenBackground()
        .navigationTitle(Text("Reklam tercihleri"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: account.personalizedOffers) { session.logConsent(.personalization, account.personalizedOffers ? "on" : "off") }
        .onChange(of: account.offersOnPhone) { session.logConsent(.offersOnPhone, account.offersOnPhone ? "on" : "off") }
        .onChange(of: account.offersOnComputer) { session.logConsent(.offersOnComputer, account.offersOnComputer ? "on" : "off") }
        .onChange(of: account.adFrequencyRaw) { session.logConsent(.adFrequency, account.adFrequencyRaw) }
        .confirmationDialog("İlgi profilin sıfırlansın mı?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Sıfırla", role: .destructive) {
                account.interestResetAt = .now
                session.logConsent(.interestReset, Date.now.ISO8601Format())
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Bugüne kadarki etkinliklerin artık önerilerde kullanılmaz. Kuponların ve puanların etkilenmez.")
        }
    }

    private var interestCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            let tags = interests.topTags()
            if tags.isEmpty {
                Text("Henüz sinyal yok. Bir vitrine bağlanıp ürünlere baktıkça burada ilgi alanların belirir.")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(tags) { tag in
                    HStack(spacing: 10) {
                        Image(systemName: tag.systemImage)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Palette.primary)
                            .frame(width: 18)
                        Text(verbatim: tag.title)
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 110, alignment: .leading)
                            .lineLimit(1)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Palette.sunk)
                                Capsule().fill(Palette.primary).frame(width: max(8, geo.size.width * tag.strength))
                            }
                        }
                        .frame(height: 8)
                    }
                }
                Button("İlgi profilimi sıfırla") { confirmReset = true }
                    .buttonStyle(.pb(.outline, compact: true))
                    .padding(.top, 2)
            }
        }
        .pbCard()
    }

    private func section<Content: View>(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title, subtitle: subtitle)
            content()
        }
    }
}
