import SwiftUI

/// "Senin için" akışındaki teklif kartı. İlk satırda teklifin neden gösterildiği yazar.
struct OfferCard: View {
    let offer: Offer
    let isSaved: Bool
    var action: () -> Void
    var onSave: () -> Void

    var body: some View {
        let accent = offer.store?.accentColor ?? Palette.primary
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(accent.opacity(0.13))
                    LookArt(look: offer.look)
                        .padding(22)
                        .padding(.bottom, 8)
                    if offer.percent > 0 {
                        Text(verbatim: AppLanguage.isEnglish ? "-\(offer.percent)%" : "-%\(offer.percent)")
                            .font(.pbNumber(14, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Palette.primary))
                            .padding(10)
                    }
                }
                .frame(height: 176)
                Text(verbatim: (offer.store?.name ?? "").uppercased())
                    .font(.pbOverline)
                    .tracking(0.8)
                    .foregroundStyle(accent)
                    .padding(.top, 6)
                Text(verbatim: offer.look.name.text)
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                PriceText(offer: offer, size: 16)
                if let reason = offer.reasons.first {
                    Label {
                        Text(verbatim: reason.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    } icon: {
                        Image(systemName: reason.systemImage)
                    }
                    .font(.system(.caption2, weight: .semibold))
                    .foregroundStyle(reason.isBehavioral ? Palette.primaryDeep : Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .overlay(alignment: .topTrailing) {
            SaveButton(isSaved: isSaved, action: onSave)
                .padding(8)
        }
    }
}

struct PriceText: View {
    let offer: Offer
    var size: CGFloat = 15

    var body: some View {
        let catalog = Catalog.shared
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: catalog.formattedPrice(offer.discountedPrice))
                .font(.pbNumber(size, weight: .bold))
                .foregroundStyle(Palette.ink)
            if offer.percent > 0 {
                Text(verbatim: catalog.formattedPrice(offer.look.price))
                    .font(.system(size: size * 0.75, weight: .semibold))
                    .strikethrough()
                    .foregroundStyle(Palette.inkFaint)
            }
        }
    }
}

struct SaveButton: View {
    let isSaved: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isSaved ? "heart.fill" : "heart")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(isSaved ? Palette.primary : Palette.ink)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Palette.surface))
                .shadow(color: Palette.shadow, radius: 6, y: 2)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressScaleStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: isSaved)
        .accessibilityLabel(Text(isSaved ? "Kayıttan çıkar" : "Kaydet"))
    }
}

/// Teklif ayrıntısı + "Neden bunu görüyorum?" — hangi verinin kullanıldığı açıkça yazar.
struct OfferDetailSheet: View {
    let offer: Offer
    @Bindable var account: Account
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill((offer.store?.accentColor ?? Palette.primary).opacity(0.13))
                        LookArt(look: offer.look)
                            .padding(40)
                        if let store = offer.store {
                            StoreBadge(store: store, size: 40)
                                .padding(16)
                        }
                    }
                    .frame(height: 280)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: offer.store?.name ?? "")
                            .font(.pbOverline)
                            .textCase(.uppercase)
                            .foregroundStyle(Palette.primaryDeep)
                        Text(verbatim: offer.look.name.text)
                            .font(.pbTitle2)
                            .foregroundStyle(Palette.ink)
                        PriceText(offer: offer, size: 20)
                        if let store = offer.store {
                            Text(verbatim: store.offer.text.text)
                                .font(.pbFootnote)
                                .foregroundStyle(Palette.inkSoft)
                        }
                    }

                    Button {
                        session.toggleSaved(offer.look)
                    } label: {
                        Label(account.isSaved(offer.id) ? "Kaydedildi" : "Kaydet",
                              systemImage: account.isSaved(offer.id) ? "heart.fill" : "heart")
                    }
                    .buttonStyle(.pb(account.isSaved(offer.id) ? .outline : .secondary))

                    whyCard

                    NavigationLink {
                        AdPreferencesView(account: account)
                    } label: {
                        HStack {
                            Label("Reklam tercihlerini yönet", systemImage: "slider.horizontal.3")
                                .font(.system(.subheadline, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(Palette.inkFaint)
                        }
                        .pbCard(padding: 16)
                    }
                    .buttonStyle(.plain)
                }
                .padding(20)
            }
            .pbScreenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kapat") { dismiss() }
                        .foregroundStyle(Palette.ink)
                }
            }
        }
    }

    private var whyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Neden bunu görüyorum?", systemImage: "questionmark.circle.fill")
                .font(.pbHeadline)
                .foregroundStyle(Palette.ink)
            if offer.reasons.isEmpty {
                Text("Bu ürün, mağazanın şu anki vitrin teklifi olduğu için gösteriliyor.")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
            }
            ForEach(offer.reasons, id: \.self) { reason in
                HStack(alignment: .top, spacing: 12) {
                    IconTile(systemName: reason.systemImage,
                             tint: reason.isBehavioral ? Palette.primary : Palette.mint,
                             background: reason.isBehavioral ? Palette.primarySoft : Palette.mintSoft,
                             size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: reason.text)
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                        Text(source(of: reason))
                            .font(.pbCaption)
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
            }
            Divider().overlay(Palette.line)
            Label("Bu öneri telefonunda hesaplandı. Etkinliğin hiçbir mağazayla paylaşılmadı.", systemImage: "iphone")
                .font(.pbFootnote)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .pbCard()
    }

    private func source(of reason: OfferReason) -> LocalizedStringKey {
        switch reason {
        case .saved: "Kaynak: senin kaydın"
        case .profile: "Kaynak: Tarzım (senin verdiğin bilgiler)"
        default: "Kaynak: Passby'daki etkinliğin"
        }
    }
}
