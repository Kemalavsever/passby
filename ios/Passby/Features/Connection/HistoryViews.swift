import SwiftUI

// MARK: - İzin geçmişi

extension ConsentRecord {
    var systemImage: String {
        switch kind {
        case .terms: "doc.text.fill"
        case .shareLevel: value == ShareLevel.personal.rawValue ? "person.crop.circle.fill" : "eye.slash.fill"
        case .bluetooth: "dot.radiowaves.left.and.right"
        case .location: "location.fill"
        case .localNetwork: "wifi"
        case .notifications: "bell.badge.fill"
        case .camera: "camera.fill"
        case .personalization: "sparkles"
        case .offersOnPhone: "iphone"
        case .offersOnComputer: "laptopcomputer"
        case .adFrequency: "megaphone.fill"
        case .interestReset: "arrow.counterclockwise"
        case .background: "moon.zzz.fill"
        case .incognito: "eye.slash.circle.fill"
        case .demoMode: "figure.walk"
        }
    }

    var tint: Color {
        switch value {
        case "granted", "on", "v1", ShareLevel.anonymous.rawValue: Palette.mint
        case "denied", "restricted": Palette.berry
        case ShareLevel.personal.rawValue: Palette.primary
        default: Palette.inkSoft
        }
    }

    var title: LocalizedStringKey {
        let state = PermissionState(rawValue: value)
        switch kind {
        case .terms: return "Kullanım ve gizlilik koşulları kabul edildi"
        case .shareLevel:
            return value == ShareLevel.personal.rawValue ? "Paylaşım seviyesi: Kişisel profil" : "Paylaşım seviyesi: Sadece anonim veri"
        case .background: return value == "on" ? "Arka plan taraması açıldı" : "Arka plan taraması kapatıldı"
        case .incognito: return value == "on" ? "Görünmez mod açıldı" : "Görünmez mod kapatıldı"
        case .demoMode: return value == "on" ? "Demo modu açıldı" : "Demo modu kapatıldı"
        case .personalization: return value == "on" ? "Davranışa göre kişiselleştirme açıldı" : "Davranışa göre kişiselleştirme kapatıldı"
        case .offersOnPhone: return value == "on" ? "Telefonda teklif bildirimi açıldı" : "Telefonda teklif bildirimi kapatıldı"
        case .offersOnComputer: return value == "on" ? "Bilgisayarda teklif gösterimi açıldı" : "Bilgisayarda teklif gösterimi kapatıldı"
        case .adFrequency:
            switch AdFrequency(rawValue: value) {
            case .rare: return "Teklif sıklığı: Az"
            case .often: return "Teklif sıklığı: Sık"
            default: return "Teklif sıklığı: Normal"
            }
        case .interestReset: return "İlgi profili sıfırlandı"
        case .bluetooth, .location, .localNetwork, .notifications, .camera:
            switch (kind, state) {
            case (.bluetooth, .granted): return "Bluetooth izni verildi"
            case (.bluetooth, .denied): return "Bluetooth izni reddedildi"
            case (.bluetooth, .off): return "Bluetooth kapalı"
            case (.bluetooth, .unsupported): return "Bluetooth bu cihazda desteklenmiyor"
            case (.location, .granted): return "Konum izni verildi"
            case (.location, .denied): return "Konum izni reddedildi"
            case (.localNetwork, .granted): return "Yerel ağ izni verildi"
            case (.localNetwork, .denied): return "Yerel ağ izni reddedildi"
            case (.notifications, .granted): return "Bildirim izni verildi"
            case (.notifications, .denied): return "Bildirim izni reddedildi"
            case (.camera, .granted): return "Kamera izni verildi"
            case (.camera, .denied): return "Kamera izni reddedildi"
            default: return "İzin durumu değişti"
            }
        }
    }
}

struct ConsentHistoryView: View {
    let account: Account

    private var groups: [(day: Date, records: [ConsentRecord])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: account.consents) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { day in
            (day, grouped[day]!.sorted { $0.date > $1.date })
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Verdiğin ya da geri aldığın her izin, zamanıyla birlikte burada tutulur. Kayıtlar silinemez; hesap silinince tamamen yok olur.")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                ForEach(groups, id: \.day) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(group.day, format: .dateTime.day().month(.wide).year())
                            .font(.pbOverline)
                            .textCase(.uppercase)
                            .foregroundStyle(Palette.primaryDeep)
                            .padding(.bottom, 10)
                        ForEach(Array(group.records.enumerated()), id: \.element.id) { offset, record in
                            HStack(alignment: .top, spacing: 14) {
                                VStack(spacing: 0) {
                                    IconTile(systemName: record.systemImage, tint: record.tint, background: record.tint.opacity(0.14), size: 34)
                                    if offset < group.records.count - 1 {
                                        Rectangle().fill(Palette.line).frame(width: 2).frame(maxHeight: .infinity)
                                    }
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.title)
                                        .font(.system(.subheadline, weight: .semibold))
                                        .foregroundStyle(Palette.ink)
                                    Text(record.date, format: .dateTime.hour().minute().second())
                                        .font(.pbCaption)
                                        .foregroundStyle(Palette.inkFaint)
                                }
                                .padding(.bottom, 16)
                                Spacer()
                            }
                        }
                    }
                    .pbCard(padding: 16)
                }
            }
            .padding(20)
        }
        .pbScreenBackground()
        .navigationTitle(Text("İzin geçmişi"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Vitrinlere gönderilenler

struct ShareReceiptsView: View {
    let account: Account

    private static let fieldTitles: [String: LocalizedStringKey] = [
        "fit": "Kalıp", "sizes": "Bedenler", "height": "Boy", "styles": "Stiller",
        "colors": "Renkler", "categories": "Kategoriler", "firstName": "Ad", "purchaseHistory": "Alışveriş geçmişi",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Her \"Vitrini Ele Geçir\" bağlantısında hangi bilgilerin paylaşıldığının kaydı.")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                if account.receipts.isEmpty {
                    EmptyState(systemImage: "doc.text.magnifyingglass", title: "Henüz paylaşım yok",
                               message: "Bir vitrine bağlandığında burada ne gönderildiğini görürsün.")
                        .pbCard()
                }
                ForEach(account.receipts.sorted { $0.date > $1.date }) { receipt in
                    let store = Catalog.shared.store(receipt.storeId)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            if let store { StoreBadge(store: store, size: 38) }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: store?.name ?? receipt.storeId)
                                    .font(.pbHeadline)
                                    .foregroundStyle(Palette.ink)
                                Text(receipt.date, format: .dateTime.day().month().hour().minute())
                                    .font(.pbCaption)
                                    .foregroundStyle(Palette.inkSoft)
                            }
                            Spacer()
                            Tag(receipt.level.shortTitle, systemImage: receipt.level.systemImage, tint: receipt.level.tint,
                                fill: receipt.level.tint.opacity(0.14))
                        }
                        FlowLayout(spacing: 6, lineSpacing: 6) {
                            ForEach(receipt.fields, id: \.self) { field in
                                Tag(Self.fieldTitles[field] ?? "—", tint: Palette.ink, fill: Palette.sunk)
                            }
                        }
                        Label(receipt.deliveredToDisplay ? "Vitrin ekranına iletildi" : "Vitrine ulaşılamadı, yalnızca önizleme",
                              systemImage: receipt.deliveredToDisplay ? "checkmark.circle.fill" : "wifi.slash")
                            .font(.pbCaption)
                            .foregroundStyle(receipt.deliveredToDisplay ? Palette.mint : Palette.inkSoft)
                    }
                    .pbCard(padding: 16)
                }
            }
            .padding(20)
        }
        .pbScreenBackground()
        .navigationTitle(Text("Vitrinlere gönderilenler"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
