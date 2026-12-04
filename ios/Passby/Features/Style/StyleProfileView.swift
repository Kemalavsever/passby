import SwiftUI

/// Tarzım: vitrindeki avatar ve öneriler için kullanıcının kendi verdiği bilgiler (kalıp, ölçü, beden, renk, stil).
struct StyleProfileView: View {
    @Bindable var account: Account

    var body: some View {
        ScrollView {
            if let style = account.style {
                StyleProfileContent(account: account, style: style)
            }
        }
        .pbScreenBackground()
        .navigationTitle(Text("Tarzım"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct StyleProfileContent: View {
    let account: Account
    @Bindable var style: StyleProfile
    @Environment(AppSession.self) private var session

    private var catalog: Catalog { .shared }

    /// Avatarın üzerinde gösterilecek, profile en uygun görünüm.
    private var avatarLook: Look? {
        let payload = TakeoverPayload(store: catalog.stores[0], account: account)
        let ranked = Recommender.rank(catalog.looks.filter { ["top", "long", "full"].contains(catalog.garment(for: $0)?.slot ?? "") }, payload: payload)
        return ranked.first.flatMap { catalog.look($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            avatarCard

            section("Kalıp tercihin", subtitle: "Vitrin sana hangi kalıpları göstersin?") {
                FitPicker(selection: $style.fit)
            }

            section("Ölçülerin", subtitle: "Avatarın ve beden önerilerin bunlara göre hesaplanır.") {
                VStack(spacing: 16) {
                    MeasureSlider(title: "Boy", value: $style.heightCm, range: 140...210, unit: "cm")
                    MeasureSlider(title: "Kilo", value: $style.weightKg, range: 40...140, unit: "kg")
                    MeasureSlider(title: "Göğüs", value: $style.chestCm, range: 70...130, unit: "cm")
                    MeasureSlider(title: "Bel", value: $style.waistCm, range: 55...120, unit: "cm")
                    MeasureSlider(title: "Kalça", value: $style.hipCm, range: 75...135, unit: "cm")
                    if style.suggestedTopSize != style.topSize {
                        HStack(spacing: 10) {
                            Image(systemName: "ruler.fill")
                                .foregroundStyle(Palette.primary)
                            Text("Ölçülerine göre üst beden önerimiz: \(style.suggestedTopSize)")
                                .font(.pbFootnote)
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            Button("Uygula") { style.topSize = style.suggestedTopSize }
                                .buttonStyle(.pb(.secondary, compact: true))
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.primarySoft.opacity(0.5)))
                    }
                }
                .pbCard()
            }

            section("Bedenlerin") {
                VStack(alignment: .leading, spacing: 14) {
                    sizeRow("Üst", options: catalog.sizes.top, selection: $style.topSize)
                    sizeRow("Alt (bel)", options: catalog.sizes.bottom, selection: $style.bottomSize)
                    sizeRow("Ayakkabı", options: catalog.sizes.shoe, selection: $style.shoeSize)
                }
                .pbCard()
            }

            section("Sevdiğin renkler") {
                ColorSwatchGrid(selection: $style.favoriteColors)
                    .pbCard()
            }

            section("Tarzın", subtitle: "Etiketlere dokunarak seç.") {
                TagCloudPicker(items: catalog.styles, selection: $style.styleTags)
            }

            section("İlgilendiğin kategoriler") {
                TagCloudPicker(items: catalog.categories, selection: $style.categories)
            }

            section("Geçmiş alışverişler", subtitle: "Kişisel paylaşımda vitrin önerilerini bunlarla eşleştirir.") {
                PurchaseHistoryList(purchases: account.purchases)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 24)
        .onChange(of: style.heightCm) { measurementsChanged() }
        .onChange(of: style.weightKg) { measurementsChanged() }
        .onChange(of: style.chestCm) { measurementsChanged() }
        .onChange(of: style.waistCm) { measurementsChanged() }
        .onChange(of: style.hipCm) { measurementsChanged() }
        .onChange(of: style.favoriteColors) { touch() }
        .onChange(of: style.styleTags) { touch() }
        .onChange(of: style.categories) { touch() }
        .onChange(of: style.fitRaw) { touch() }
    }

    private var avatarCard: some View {
        HStack(alignment: .center, spacing: 16) {
            MannequinView(look: avatarLook, heightCm: style.heightCm)
                .frame(width: 104, height: 210)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Palette.primarySoft.opacity(0.55))
                )
            VStack(alignment: .leading, spacing: 12) {
                Text("Vitrindeki avatarın")
                    .font(.pbTitle3)
                    .foregroundStyle(Palette.ink)
                Text("Ölçülerine göre ölçeklenir; vitrinde kıyafetleri bunun üzerinde denersin.")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    ProgressRing(progress: style.completion, lineWidth: 6)
                        .frame(width: 44, height: 44)
                        .overlay(
                            Text(verbatim: "\(Int(style.completion * 100))")
                                .font(.pbNumber(13, weight: .bold))
                                .foregroundStyle(Palette.ink)
                        )
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Profil tamamlama")
                            .font(.pbCaption)
                            .foregroundStyle(Palette.inkSoft)
                        Text(style.completion >= 1 ? "Harika, eksiksiz!" : "Doldurdukça öneriler isabetlenir")
                            .font(.system(.footnote, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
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

    private func sizeRow(_ title: LocalizedStringKey, options: [String], selection: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.pbCaption)
                .foregroundStyle(Palette.inkSoft)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(options, id: \.self) { option in
                        let isSelected = selection.wrappedValue == option
                        Button {
                            selection.wrappedValue = option
                            touch()
                        } label: {
                            Text(verbatim: option)
                                .font(.pbNumber(15, weight: .bold))
                                .foregroundStyle(isSelected ? .white : Palette.ink)
                                .frame(minWidth: 44, minHeight: 40)
                                .padding(.horizontal, 4)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? Palette.primary : Palette.sunk))
                        }
                        .buttonStyle(PressScaleStyle())
                        .sensoryFeedback(.selection, trigger: isSelected)
                    }
                }
            }
        }
    }

    private func measurementsChanged() {
        style.measurementsSet = true
        touch()
    }

    private func touch() {
        style.updatedAt = .now
        session.save()
    }
}

struct MeasureSlider: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: String

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text(verbatim: "\(Int(value)) \(unit)")
                    .font(.pbNumber(17, weight: .bold))
                    .foregroundStyle(Palette.primaryDeep)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: value))
            }
            Slider(value: Binding(get: { value }, set: { value = $0.rounded() }), in: range) { Text(title) }
                .tint(Palette.primary)
        }
    }
}

private struct PurchaseHistoryList: View {
    let purchases: [Purchase]

    var body: some View {
        let catalog = Catalog.shared
        VStack(spacing: 0) {
            if purchases.isEmpty {
                EmptyState(systemImage: "bag", title: "Henüz alışveriş yok", message: "Passby kuponlarıyla yaptığın alışverişler burada görünür.")
            }
            ForEach(Array(purchases.sorted { $0.date > $1.date }.enumerated()), id: \.element.id) { offset, purchase in
                let look = purchase.lookId.flatMap(catalog.look)
                HStack(spacing: 12) {
                    if let look {
                        LookThumbnail(look: look, size: 52)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: look?.name.text ?? purchase.categoryId)
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                        Text(verbatim: "\(catalog.store(purchase.storeId)?.name ?? "") · \(purchase.size)")
                            .font(.pbFootnote)
                            .foregroundStyle(Palette.inkSoft)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(verbatim: catalog.formattedPrice(purchase.price))
                            .font(.pbNumber(15, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text(purchase.date, format: .dateTime.day().month(.abbreviated).year())
                            .font(.pbCaption)
                            .foregroundStyle(Palette.inkFaint)
                    }
                }
                .padding(.vertical, 10)
                if offset < purchases.count - 1 {
                    Divider().overlay(Palette.line)
                }
            }
        }
        .pbCard(padding: 14)
    }
}
