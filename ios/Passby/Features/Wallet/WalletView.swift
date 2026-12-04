import SwiftUI

struct WalletView: View {
    private enum Filter: Hashable { case active, expiring, used }

    @Bindable var account: Account
    @State private var filter: Filter = .active
    @State private var selected: Coupon?

    private var coupons: [Coupon] {
        let all = account.coupons
        switch filter {
        case .active:
            return all.filter(\.isActive).sorted { $0.expiresAt < $1.expiresAt }
        case .expiring:
            return all.filter(\.isExpiringSoon).sorted { $0.expiresAt < $1.expiresAt }
        case .used:
            return all.filter { $0.isUsed || $0.isExpired }.sorted { ($0.usedAt ?? $0.expiresAt) > ($1.usedAt ?? $1.expiresAt) }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(overline: "Ödüllerin", title: "Cüzdan")
                    PointsCard(points: account.points)
                    SegmentedPills(options: [
                        (Filter.active, "Aktif"),
                        (Filter.expiring, "Bitiyor"),
                        (Filter.used, "Geçmiş"),
                    ], selection: $filter)

                    if coupons.isEmpty {
                        EmptyState(systemImage: "ticket",
                                   title: filter == .used ? "Henüz geçmiş kupon yok" : "Şimdilik kupon yok",
                                   message: "Bir vitrine bağlan, çarkı çevir; kazandığın kodlar burada birikir.")
                            .pbCard()
                    } else {
                        VStack(spacing: 14) {
                            ForEach(coupons) { coupon in
                                CouponTicket(coupon: coupon) { selected = coupon }
                            }
                        }
                    }
                    EarnInfoCard()
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .animation(.snappy, value: filter)
            }
            .pbScreenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $selected) { coupon in
                CouponDetailSheet(coupon: coupon)
            }
        }
    }
}

// MARK: - Puan kartı

enum RewardLevel {
    static func name(for points: Int) -> LocalizedStringKey {
        switch points {
        case ..<500: "Vitrin Meraklısı"
        case ..<1500: "Vitrin Kaşifi"
        default: "Vitrin Ustası"
        }
    }

    static func range(for points: Int) -> (lower: Int, upper: Int?) {
        switch points {
        case ..<500: (0, 500)
        case ..<1500: (500, 1500)
        default: (1500, nil)
        }
    }
}

struct PointsCard: View {
    let points: Int

    var body: some View {
        let range = RewardLevel.range(for: points)
        let progress = range.upper.map { Double(points - range.lower) / Double($0 - range.lower) } ?? 1
        ZStack(alignment: .topTrailing) {
            // Dekoratif logo dalgaları
            PulseRings(color: Palette.volt.opacity(0.25), count: 3)
                .frame(width: 240, height: 240)
                .offset(x: 80, y: -90)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Passby puan")
                        .font(.pbOverline)
                        .textCase(.uppercase)
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Tag(RewardLevel.name(for: points), systemImage: "star.fill", tint: Palette.night, fill: Palette.volt)
                }
                Text(verbatim: points.formatted())
                    .font(.pbNumber(52))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: Double(points)))
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.15))
                            Capsule().fill(Palette.volt).frame(width: max(8, geo.size.width * progress))
                        }
                    }
                    .frame(height: 8)
                    Group {
                        if let upper = range.upper {
                            Text("Sonraki seviyeye \(upper - points) puan")
                        } else {
                            Text("En üst seviyedesin")
                        }
                    }
                    .font(.pbCaption)
                    .foregroundStyle(.white.opacity(0.7))
                }
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.night)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 18, y: 8)
        .animation(.snappy, value: points)
    }
}

// MARK: - Kupon bileti

struct CouponTicket: View {
    let coupon: Coupon
    var action: () -> Void

    private let stubWidth: CGFloat = 100

    var body: some View {
        let store = Catalog.shared.store(coupon.storeId)
        let isInactive = coupon.isUsed || coupon.isExpired
        Button(action: action) {
            HStack(spacing: 0) {
                // Sol koçan: indirim değeri
                VStack(spacing: 2) {
                    if coupon.kindRaw == "shipping" {
                        Image(systemName: "shippingbox.fill")
                            .font(.system(size: 26, weight: .bold))
                        Text("Kargo")
                            .font(.pbCaption)
                    } else {
                        Text(verbatim: coupon.valueText)
                            .font(.pbNumber(30))
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        Text("indirim")
                            .font(.pbCaption)
                    }
                }
                .foregroundStyle(isInactive ? Palette.inkSoft : Palette.primaryDeep)
                .frame(width: stubWidth)
                .frame(maxHeight: .infinity)
                .background(isInactive ? Palette.sunk : Palette.primarySoft)

                DashedLine()
                    .stroke(Palette.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .frame(width: 1)
                    .padding(.vertical, 12)

                // Sağ taraf
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        if let store { StoreBadge(store: store, size: 24) }
                        Text(verbatim: store?.name ?? coupon.storeId)
                            .font(.system(.subheadline, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Spacer(minLength: 0)
                    }
                    Text(coupon.source.title)
                        .font(.pbFootnote)
                        .foregroundStyle(Palette.inkSoft)
                    HStack {
                        expiry
                        Spacer(minLength: 4)
                        if coupon.isActive {
                            Text("Hemen Kullan")
                                .font(.system(.footnote, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(Palette.primary))
                        }
                    }
                }
                .padding(14)
            }
            .frame(height: 128)
            .background(Palette.surface)
            .clipShape(TicketShape(notchX: stubWidth, notchRadius: 10, cornerRadius: 20))
            .overlay(TicketShape(notchX: stubWidth, notchRadius: 10, cornerRadius: 20).stroke(Palette.line, lineWidth: 1))
            .shadow(color: Palette.shadow, radius: 12, y: 6)
            .overlay(alignment: .topTrailing) {
                if isInactive {
                    Text(coupon.isUsed ? "KULLANILDI" : "SÜRESİ DOLDU")
                        .font(.pbOverline)
                        .foregroundStyle(Palette.berry)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.berry, lineWidth: 1.5))
                        .rotationEffect(.degrees(-8))
                        .padding(12)
                }
            }
            .opacity(isInactive ? 0.75 : 1)
        }
        .buttonStyle(PressScaleStyle())
    }

    @ViewBuilder private var expiry: some View {
        if coupon.isUsed, let usedAt = coupon.usedAt {
            Label {
                Text(usedAt, format: .dateTime.day().month(.abbreviated))
            } icon: {
                Image(systemName: "checkmark.circle.fill")
            }
            .font(.pbCaption)
            .foregroundStyle(Palette.inkSoft)
        } else if coupon.isExpiringSoon {
            Label {
                CountdownText(target: coupon.expiresAt)
            } icon: {
                Image(systemName: "timer")
            }
            .font(.pbNumber(13, weight: .bold))
            .foregroundStyle(Palette.berry)
        } else {
            Label {
                Text(coupon.expiresAt, format: .dateTime.day().month(.abbreviated))
            } icon: {
                Image(systemName: "calendar")
            }
            .font(.pbCaption)
            .foregroundStyle(Palette.inkSoft)
        }
    }
}

extension CouponSource {
    var title: LocalizedStringKey {
        switch self {
        case .welcome: "Hoş geldin hediyesi"
        case .game: "Vitrin çarkı ödülü"
        case .takeover: "Vitrin teklifi"
        }
    }
}

// MARK: - Puan kazanma bilgisi

private struct EarnInfoCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Nasıl puan kazanırım?")
            earnRow("wave.3.forward", "Bir vitrini ele geçir", 50)
            earnRow("person.crop.rectangle", "Sanal olarak dene", 20)
            earnRow("gift.fill", "Çarkı çevir, kazan", 100)
            earnRow("checkmark.seal.fill", "Kuponunu kullan", 150)
        }
        .pbCard()
    }

    private func earnRow(_ icon: String, _ title: LocalizedStringKey, _ points: Int) -> some View {
        HStack(spacing: 12) {
            IconTile(systemName: icon, size: 34)
            Text(title)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(Palette.ink)
            Spacer()
            Text(verbatim: "+\(points)")
                .font(.pbNumber(15, weight: .bold))
                .foregroundStyle(Palette.primaryDeep)
        }
    }
}
