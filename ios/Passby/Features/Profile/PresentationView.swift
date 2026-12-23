import SwiftUI

/// Sunum araçları: demo yürüyüşü, vitrin sunucusu bağlantısı ve tanıtımı yeniden gösterme.
struct PresentationView: View {
    @Bindable var account: Account
    @Environment(AppSession.self) private var session
    @Environment(ProximityEngine.self) private var proximity
    @AppStorage("pb.onboarded") private var onboarded = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Vitrin kaynağı")
                    VStack(alignment: .leading, spacing: 12) {
                        ToggleRow(systemImage: "figure.walk", title: "Demo yürüyüşü",
                                  message: ProximityEngine.bluetoothAvailable
                                      ? "Kapalıyken yakındaki gerçek Passby vitrinleri (ör. Passby Vitrin çalışan Mac) Bluetooth ile aranır."
                                      : "Simülatörde Bluetooth olmadığı için her zaman açık.",
                                  tint: Palette.sunDeep, isOn: $account.demoMode)
                            .disabled(!ProximityEngine.bluetoothAvailable)
                    }
                    .pbCard()
                    if proximity.source == .simulation {
                        StreetWalkCard()
                    } else {
                        LinkDiagnosticsCard()
                        if let id = proximity.nearbyStoreId, let screen = proximity.scanner.screen(for: id),
                           screen.url != nil, account.automaticScreenID != screen.id {
                            Button("Bu vitrine yaklaşınca profilimi otomatik paylaş") {
                                account.automaticScreenID = screen.id
                                session.save()
                            }
                            .buttonStyle(.pb(.outline))
                        }
                        if account.automaticScreenID != nil {
                            Button("Otomatik paylaşımı kapat") {
                                account.automaticScreenID = nil
                                session.save()
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Vitrin sunucusu (Wi‑Fi)", subtitle: "Bluetooth ile bulunan vitrin adresini kendisi söyler; yoksa Bonjour ile aranır.")
                    DisplayNetworkCard()
                }
                Button("Tanıtımı yeniden göster") { onboarded = false }
                    .buttonStyle(.pb(.outline))
            }
            .padding(20)
        }
        .pbScreenBackground()
        .navigationTitle(Text("Sunum"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: account.demoMode) { session.logConsent(.demoMode, account.demoMode ? "on" : "off") }
    }
}

/// Gerçek cihazda Bluetooth taramasının canlı durumu: duyulan vitrinler, sinyal gücü ve tahmini mesafe.
private struct LinkDiagnosticsCard: View {
    @Environment(ProximityEngine.self) private var proximity

    var body: some View {
        let scanner = proximity.scanner
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                IconTile(systemName: "dot.radiowaves.left.and.right", tint: .white, background: stateColor(scanner.state), size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Passby Link (Bluetooth)")
                        .font(.pbHeadline)
                        .foregroundStyle(Palette.ink)
                    Text(stateText(scanner.state))
                        .font(.pbFootnote)
                        .foregroundStyle(Palette.inkSoft)
                }
            }
            if scanner.screens.isEmpty {
                Text("Henüz vitrin duyulmadı. Vitrinin Bluetooth yayınını başlat ve telefonu yaklaştır.")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(scanner.screens.values.sorted { $0.rssi > $1.rssi }) { screen in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: screen.name ?? screen.storeId ?? "?")
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                        Text(verbatim: screen.url ?? "…")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Palette.inkSoft)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(verbatim: "\(Int(screen.rssi)) dBm")
                            .font(.pbNumber(14, weight: .bold))
                            .foregroundStyle(Palette.ink)
                        Text(verbatim: String(format: "≈ %.1f m", screen.distance))
                            .font(.pbCaption)
                            .foregroundStyle(screen.distance <= ProximityEngine.bleNearRadius ? Palette.mint : Palette.inkSoft)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .pbCard()
    }

    private func stateText(_ state: LinkScanner.State) -> LocalizedStringKey {
        switch state {
        case .scanning: "Yakındaki vitrinler dinleniyor"
        case .unauthorized: "Bluetooth izni yok — Ayarlar'dan aç"
        case .poweredOff: "Bluetooth kapalı"
        case .unsupported: "Bu cihaz desteklemiyor"
        case .idle: "Hazırlanıyor…"
        }
    }

    private func stateColor(_ state: LinkScanner.State) -> Color {
        switch state {
        case .scanning: Palette.mint
        case .idle: Palette.inkFaint
        default: Palette.primary
        }
    }
}

/// Vitrin sunucusu keşfi ve elle adres girişi.
struct DisplayNetworkCard: View {
    @Environment(DisplayLink.self) private var display
    @State private var draftURL = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconTile(systemName: "tv.and.mediabox", tint: healthColor, background: healthColor.opacity(0.14), size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(healthTitle)
                        .font(.pbHeadline)
                        .foregroundStyle(Palette.ink)
                    Text(verbatim: display.serverURL)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Palette.inkSoft)
                        .lineLimit(1)
                }
                Spacer()
                if display.health == .checking {
                    ProgressView().tint(Palette.primary)
                }
            }

            if !display.discovered.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Bulunan vitrinler")
                        .font(.pbCaption)
                        .foregroundStyle(Palette.inkSoft)
                    ForEach(display.discovered) { item in
                        HStack {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .foregroundStyle(Palette.mint)
                            Text(verbatim: item.name)
                                .font(.system(.subheadline, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                            Spacer()
                            if item.url?.absoluteString == display.serverURL {
                                Tag("Kullanılıyor", tint: Palette.mint, fill: Palette.mintSoft)
                            } else if item.url != nil {
                                Button("Kullan") { display.use(item) }
                                    .buttonStyle(.pb(.secondary, compact: true))
                            }
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                TextField(text: $draftURL, prompt: Text(verbatim: DisplayLink.defaultURL).foregroundStyle(Palette.inkFaint)) {
                    Text("Sunucu adresi")
                }
                .font(.system(.footnote, design: .monospaced))
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.sunk))
                Button("Test et") {
                    if !draftURL.isEmpty { display.serverURL = draftURL }
                    Task { await display.checkHealth() }
                }
                .buttonStyle(.pb(.primary, compact: true))
            }
        }
        .pbCard()
        .onAppear { draftURL = display.serverURL }
    }

    private var healthColor: Color {
        switch display.health {
        case .online: Palette.mint
        case .offline: Palette.berry
        default: Palette.sun
        }
    }

    private var healthTitle: LocalizedStringKey {
        switch display.health {
        case .online(let name): "Bağlı: \(name)"
        case .offline: "Vitrin sunucusuna ulaşılamıyor"
        case .checking: "Kontrol ediliyor…"
        case .unknown: "Henüz test edilmedi"
        }
    }
}
