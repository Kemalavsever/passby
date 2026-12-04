import SwiftUI

/// Kayıttan hemen sonra iki adım: 1) tarzın, 2) gizlilik (paylaşım seviyesi, kişiselleştirme izni, cihaz izinleri).
struct SetupFlowView: View {
    @Bindable var account: Account
    @Environment(AppSession.self) private var session
    @Environment(PermissionsManager.self) private var permissions
    @State private var step = 0

    private let stepCount = 2

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if step == 0 {
                        styleStep
                    } else {
                        privacyStep
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .id(step)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
            }
            bottomBar
        }
        .pbScreenBackground()
        .animation(.snappy(duration: 0.35), value: step)
    }

    // MARK: Üst / alt çubuk

    private var topBar: some View {
        HStack(spacing: 14) {
            IconButton(systemName: "chevron.left") { step -= 1 }
                .opacity(step == 0 ? 0 : 1)
                .disabled(step == 0)
            HStack(spacing: 6) {
                ForEach(0..<stepCount, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? Palette.primary : Palette.line)
                        .frame(height: 6)
                }
            }
            Text(verbatim: "\(step + 1)/\(stepCount)")
                .font(.pbNumber(14, weight: .bold))
                .foregroundStyle(Palette.inkSoft)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            Button(action: next) {
                Text(step == stepCount - 1 ? "Bitir ve vitrinleri keşfet" : "Devam")
            }
            .buttonStyle(.pb(step == stepCount - 1 ? .signature : .primary))
            if step == 0 {
                Button("Sonra doldururum", action: next)
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(Palette.inkSoft)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Palette.canvas)
    }

    // MARK: Adımlar

    @ViewBuilder private var styleStep: some View {
        stepHeader(overline: "Adım 1 · Tarzın", title: "Seni biraz tanıyalım, \(account.firstName)",
                   message: "Vitrinler sana ne göstereceğini buna göre seçer. İstediğin zaman Profil → Tarzım'dan değiştirebilirsin.")
        if let style = account.style {
            StyleQuickEditor(style: style)
        }
    }

    @ViewBuilder private var privacyStep: some View {
        stepHeader(overline: "Adım 2 · Gizlilik", title: "Kontrol sende",
                   message: "Vitrin seni ne kadar tanısın, teklifler neye göre seçilsin? Hepsini sonradan Profil'den değiştirebilirsin.")
        ShareLevelPicker(level: $account.shareLevel)
        ToggleRow(systemImage: "sparkles", title: "Davranışıma göre kişiselleştir",
                  message: "Vitrinlerde baktığın ve denediğin ürünler “Senin için” tekliflerini şekillendirsin. Veriler cihazında kalır.",
                  isOn: $account.personalizedOffers)
            .pbCard()
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Cihaz izinleri", subtitle: "Hepsi isteğe bağlı; ne verdiysen o kadar çalışır.")
            VStack(spacing: 14) {
                ForEach(DevicePermission.allCases, id: \.self) { permission in
                    PermissionRow(permission: permission)
                    if permission != DevicePermission.allCases.last { Divider().overlay(Palette.line) }
                }
            }
            .pbCard()
        }
    }

    private func stepHeader(overline: LocalizedStringKey, title: LocalizedStringKey, message: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(overline)
                .font(.pbOverline)
                .tracking(1.1)
                .textCase(.uppercase)
                .foregroundStyle(Palette.primaryDeep)
            Text(title)
                .font(.pbDisplay(26))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(.pbCallout)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func next() {
        if step < stepCount - 1 {
            step += 1
            return
        }
        session.logConsent(.shareLevel, account.shareLevel.rawValue)
        session.logConsent(.personalization, account.personalizedOffers ? "on" : "off")
        account.style?.updatedAt = .now
        account.hasCompletedSetup = true
        session.save()
    }
}

/// Kurulumdaki hızlı tarz düzenleyici: kalıp, stiller, renkler.
struct StyleQuickEditor: View {
    @Bindable var style: StyleProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Kalıp tercihin")
                FitPicker(selection: $style.fit)
            }
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Tarzın", subtitle: "Birden fazla seçebilirsin.")
                TagCloudPicker(items: Catalog.shared.styles, selection: $style.styleTags)
            }
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Sevdiğin renkler")
                ColorSwatchGrid(selection: $style.favoriteColors)
            }
        }
    }
}
