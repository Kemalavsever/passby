import SwiftUI

/// Gizlilik & Bağlantı: uygulamanın vitrinlerle nasıl haberleşeceğini ve ne paylaşacağını kullanıcı yönetir.
struct PrivacyView: View {
    @Bindable var account: Account
    @Environment(AppSession.self) private var session
    @Environment(PermissionsManager.self) private var permissions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                statusHero

                section("Paylaşım seviyesi", subtitle: "Her vitrin bağlantısında bu seçim uygulanır.") {
                    ShareLevelPicker(level: $account.shareLevel)
                }

                section("Cihaz izinleri", subtitle: "Sistem ayarlarındaki gerçek durum gösterilir.") {
                    VStack(spacing: 14) {
                        ForEach(DevicePermission.allCases, id: \.self) { permission in
                            PermissionRow(permission: permission)
                            if permission != DevicePermission.allCases.last { Divider().overlay(Palette.line) }
                        }
                    }
                    .pbCard()
                }

                section("Arka plan") {
                    ToggleRow(systemImage: "moon.zzz.fill", title: "Arka planda açık kalsın",
                              message: "Telefon cebindeyken de yakındaki vitrinleri Bluetooth ile fark eder. Telefonun hiçbir şey yayınlamaz, yalnızca dinler.",
                              isOn: $account.backgroundScanning)
                        .pbCard()
                }

                section("Kayıtlar") {
                    VStack(spacing: 0) {
                        NavigationLink {
                            ConsentHistoryView(account: account)
                        } label: {
                            linkRow("clock.arrow.circlepath", "İzin geçmişi", count: account.consents.count)
                        }
                        Divider().overlay(Palette.line)
                        NavigationLink {
                            ShareReceiptsView(account: account)
                        } label: {
                            linkRow("doc.text.magnifyingglass", "Vitrinlere gönderilenler", count: account.receipts.count)
                        }
                    }
                    .pbCard(padding: 6)
                }

                Label("Tüm verilerin yalnızca bu cihazda saklanır. Hesabından dışa aktarabilir ya da tamamen silebilirsin.", systemImage: "iphone.gen3")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .pbScreenBackground()
        .navigationTitle(Text("Gizlilik & Bağlantı"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: account.shareLevel) { session.logConsent(.shareLevel, account.shareLevel.rawValue) }
        .onChange(of: account.backgroundScanning) { session.logConsent(.background, account.backgroundScanning ? "on" : "off") }
        .onChange(of: account.incognito) { session.logConsent(.incognito, account.incognito ? "on" : "off") }
        .onAppear { permissions.refresh() }
    }

    // MARK: Durum kartı

    private var statusHero: some View {
        let live = !account.incognito
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        PulsingDot(color: live ? Palette.mint : Palette.inkFaint, size: 9, isPulsing: live)
                        Text(live ? "Görünürsün" : "Görünmez moddasın")
                            .font(.pbTitle3)
                            .foregroundStyle(Palette.ink)
                    }
                    Text(live
                         ? (account.shareLevel == .anonymous ? "Vitrinler seni yalnızca beden ve tarzınla tanır." : "Vitrinler seni adınla karşılar.")
                         : "Hiçbir vitrine veri gönderilmiyor, bildirim gelmiyor.")
                        .font(.pbFootnote)
                        .foregroundStyle(Palette.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle(isOn: Binding(get: { !account.incognito }, set: { account.incognito = !$0 })) {
                    Text("Görünür")
                }
                .labelsHidden()
                .tint(Palette.mint)
            }
            HStack(spacing: 10) {
                statTile(value: "\(permissions.grantedCount)/\(DevicePermission.allCases.count)", label: "İzin açık")
                statTile(value: account.shareLevel == .anonymous ? String(localized: "Anonim") : String(localized: "Kişisel"), label: "Seviye")
                statTile(value: account.personalizedOffers ? String(localized: "Kişisel") : String(localized: "Tarz"), label: "Teklifler")
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(live ? Palette.mintSoft.opacity(0.7) : Palette.sunk)
        )
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(live ? Palette.mint.opacity(0.35) : Palette.line, lineWidth: 1.5))
        .animation(.snappy, value: account.incognito)
    }

    private func statTile(value: String, label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: value)
                .font(.pbNumber(17, weight: .bold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.pbCaption)
                .foregroundStyle(Palette.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.surface.opacity(0.85)))
    }

    private func section<Content: View>(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title, subtitle: subtitle)
            content()
        }
    }

    private func linkRow(_ icon: String, _ title: LocalizedStringKey, count: Int) -> some View {
        HStack(spacing: 12) {
            IconTile(systemName: icon, size: 36)
            Text(title)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(Palette.ink)
            Spacer()
            Text(verbatim: "\(count)")
                .font(.pbNumber(14, weight: .bold))
                .foregroundStyle(Palette.inkSoft)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.inkFaint)
        }
        .padding(10)
        .contentShape(Rectangle())
    }
}
