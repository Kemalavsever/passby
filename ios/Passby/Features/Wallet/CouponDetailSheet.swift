import SwiftUI
import UIKit

struct CouponDetailSheet: View {
    let coupon: Coupon
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @State private var copied = false

    var body: some View {
        let store = Catalog.shared.store(coupon.storeId)
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    HStack(spacing: 10) {
                        if let store { StoreBadge(store: store, size: 36) }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: store?.name ?? "")
                                .font(.pbHeadline)
                                .foregroundStyle(Palette.ink)
                            Text(coupon.source.title)
                                .font(.pbFootnote)
                                .foregroundStyle(Palette.inkSoft)
                        }
                        Spacer()
                    }

                    VStack(spacing: 4) {
                        Text(verbatim: coupon.valueText)
                            .font(.pbDisplay(46))
                            .foregroundStyle(Palette.primary)
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                        if coupon.isActive {
                            HStack(spacing: 6) {
                                Image(systemName: "timer")
                                if coupon.isExpiringSoon {
                                    CountdownText(target: coupon.expiresAt)
                                } else {
                                    Text("Son gün: \(coupon.expiresAt.formatted(.dateTime.day().month(.wide).hour().minute()))")
                                }
                            }
                            .font(.pbNumber(15, weight: .bold))
                            .foregroundStyle(coupon.isExpiringSoon ? Palette.berry : Palette.inkSoft)
                        }
                    }

                    QRCodeView(text: coupon.qrPayload)
                        .padding(18)
                        .frame(width: 230, height: 230)
                        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Palette.line))
                        .opacity(coupon.isActive ? 1 : 0.3)

                    Button {
                        UIPasteboard.general.string = coupon.code
                        copied = true
                    } label: {
                        HStack(spacing: 8) {
                            Text(verbatim: coupon.code)
                                .font(.system(.title3, design: .monospaced, weight: .bold))
                            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 14, weight: .bold))
                        }
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Palette.sunk))
                    }
                    .buttonStyle(PressScaleStyle())
                    .sensoryFeedback(.success, trigger: copied)

                    Text("Kasada bu QR kodu okut ya da online alışverişte kodu kullan.")
                        .font(.pbFootnote)
                        .foregroundStyle(Palette.inkSoft)
                        .multilineTextAlignment(.center)

                    if coupon.isActive {
                        VStack(spacing: 10) {
                            NavigationLink {
                                CheckoutView(coupon: coupon) { dismiss() }
                            } label: {
                                Label("Hemen Kullan · Online", systemImage: "bag.fill")
                            }
                            .buttonStyle(.pb(.primary))
                            Button("Mağazada kullandım") {
                                markUsed()
                                dismiss()
                            }
                            .buttonStyle(.pb(.outline))
                        }
                    }
                }
                .padding(24)
            }
            .pbScreenBackground()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kapat") { dismiss() }
                        .foregroundStyle(Palette.ink)
                }
            }
        }
        .presentationDetents([.large])
        .presentationCornerRadius(32)
    }

    private func markUsed() {
        coupon.usedAt = .now
        session.recordActivity(.couponUsed, store: coupon.storeId, points: 150)
    }
}

/// Ödeme adımı taklidi. Gerçek üründe mağazanın e-ticaret ödeme sayfasına yönlendirme olur.
struct CheckoutView: View {
    let coupon: Coupon
    var onFinish: () -> Void
    @Environment(AppSession.self) private var session
    @State private var isPaid = false

    private var look: Look? {
        let catalog = Catalog.shared
        let ranked = session.account.map { Recommender.rank(catalog.looks(for: coupon.storeId), payload: TakeoverPayload(store: catalog.store(coupon.storeId)!, account: $0)) }
        return ranked?.first.flatMap { catalog.look($0.id) } ?? catalog.looks(for: coupon.storeId).first
    }

    var body: some View {
        let catalog = Catalog.shared
        let subtotal = look?.price ?? 0
        let discount = coupon.kindRaw == "percent" ? (subtotal * Double(coupon.value) / 100).rounded() : 0
        let shipping: Double = coupon.kindRaw == "shipping" ? 0 : 49
        let total = subtotal - discount + shipping

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Ödeme adımı")
                        .font(.pbTitle2)
                        .foregroundStyle(Palette.ink)
                    Tag("Demo", tint: Palette.inkSoft, fill: Palette.sunk)
                }
                if let look {
                    HStack(spacing: 14) {
                        LookThumbnail(look: look, size: 76)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: look.name.text)
                                .font(.pbHeadline)
                                .foregroundStyle(Palette.ink)
                            Text(verbatim: catalog.store(look.store)?.name ?? "")
                                .font(.pbFootnote)
                                .foregroundStyle(Palette.inkSoft)
                            Text(verbatim: catalog.formattedPrice(look.price))
                                .font(.pbNumber(16, weight: .bold))
                                .foregroundStyle(Palette.ink)
                        }
                        Spacer()
                    }
                    .pbCard(padding: 14)
                }
                VStack(spacing: 12) {
                    summaryRow("Ara toplam", catalog.formattedPrice(subtotal))
                    summaryRow("Kupon (\(coupon.valueText))", "−" + catalog.formattedPrice(discount), tint: Palette.mint)
                    summaryRow("Kargo", shipping == 0 ? String(localized: "Ücretsiz") : catalog.formattedPrice(shipping))
                    Divider().overlay(Palette.line)
                    HStack {
                        Text("Toplam")
                            .font(.pbHeadline)
                        Spacer()
                        Text(verbatim: catalog.formattedPrice(total))
                            .font(.pbNumber(24))
                    }
                    .foregroundStyle(Palette.ink)
                }
                .pbCard()

                if isPaid {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(Palette.mint)
                            .symbolEffect(.bounce, value: isPaid)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Kupon uygulandı")
                                .font(.pbHeadline)
                            Text("+150 Passby puan kazandın.")
                                .font(.pbFootnote)
                                .foregroundStyle(Palette.inkSoft)
                        }
                        .foregroundStyle(Palette.ink)
                    }
                    .pbCard(fill: Palette.mintSoft)
                    .transition(.scale.combined(with: .opacity))
                    Button("Cüzdana dön", action: onFinish)
                        .buttonStyle(.pb(.primary))
                } else {
                    Button {
                        coupon.usedAt = .now
                        session.recordActivity(.couponUsed, store: coupon.storeId, points: 150)
                        withAnimation(.spring(duration: 0.5)) { isPaid = true }
                    } label: {
                        Label("Kuponu uygula ve öde", systemImage: "lock.fill")
                    }
                    .buttonStyle(.pb(.signature))
                }

                Text("Bu bir prototiptir; gerçek ödeme alınmaz. Canlı sistemde mağazanın e-ticaret ödeme sayfasına kupon uygulanmış olarak yönlendirilirsin.")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
            }
            .padding(24)
        }
        .pbScreenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: isPaid)
    }

    private func summaryRow(_ title: LocalizedStringKey, _ value: String, tint: Color = Palette.ink) -> some View {
        HStack {
            Text(title)
                .font(.pbCallout)
                .foregroundStyle(Palette.inkSoft)
            Spacer()
            Text(verbatim: value)
                .font(.pbNumber(16, weight: .bold))
                .foregroundStyle(tint)
        }
    }
}
