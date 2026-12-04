import SwiftUI

// Bağlantı & izin yönetimi bileşenleri (kurulum akışı ve Bağlantı sekmesi ortak kullanır).

extension ShareLevel {
    var title: LocalizedStringKey {
        switch self {
        case .anonymous: "Sadece anonim veri"
        case .personal: "Kişisel profilim"
        }
    }

    var subtitle: LocalizedStringKey {
        switch self {
        case .anonymous: "Vitrin yalnızca beden ve tarzını görür. Kim olduğunu bilmez."
        case .personal: "Vitrin seni adınla karşılar, geçmiş alışverişlerinle eşleştirir."
        }
    }

    var systemImage: String {
        switch self {
        case .anonymous: "eye.slash.fill"
        case .personal: "person.crop.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .anonymous: Palette.mint
        case .personal: Palette.primary
        }
    }

    var shared: [LocalizedStringKey] {
        switch self {
        case .anonymous: ["Beden", "Stil etiketleri", "Renkler"]
        case .personal: ["Adın", "Beden & stil", "Geçmiş alışverişler"]
        }
    }

    var withheld: [LocalizedStringKey] {
        switch self {
        case .anonymous: ["Ad", "E-posta", "Alışveriş geçmişi", "Konum"]
        case .personal: ["E-posta", "Konum"]
        }
    }

    var shortTitle: LocalizedStringKey {
        switch self {
        case .anonymous: "Anonim"
        case .personal: "Kişisel"
        }
    }
}

/// İki büyük seçilebilir kart: anonim / kişisel.
struct ShareLevelPicker: View {
    @Binding var level: ShareLevel

    var body: some View {
        VStack(spacing: 12) {
            ForEach(ShareLevel.allCases, id: \.self) { option in
                ShareLevelCard(level: option, isSelected: level == option) {
                    withAnimation(.spring(duration: 0.35)) { level = option }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: level)
    }
}

private struct ShareLevelCard: View {
    let level: ShareLevel
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    IconTile(systemName: level.systemImage, tint: isSelected ? .white : level.tint,
                             background: isSelected ? level.tint : level.tint.opacity(0.14), size: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(level.title)
                            .font(.pbHeadline)
                            .foregroundStyle(Palette.ink)
                        Text(level.subtitle)
                            .font(.pbFootnote)
                            .foregroundStyle(Palette.inkSoft)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if level == .anonymous {
                            Tag("Önerilen", systemImage: "hand.thumbsup.fill", tint: Palette.mint, fill: Palette.mintSoft)
                                .padding(.top, 2)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(isSelected ? level.tint : Palette.line)
                }
                if isSelected {
                    VStack(alignment: .leading, spacing: 8) {
                        fieldRow(label: "Paylaşılan", items: level.shared, systemImage: "arrow.up.right", tint: level.tint)
                        fieldRow(label: "Paylaşılmayan", items: level.withheld, systemImage: "nosign", tint: Palette.inkSoft)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Palette.surface))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(isSelected ? level.tint : Palette.line, lineWidth: isSelected ? 2 : 1)
            )
            .shadow(color: isSelected ? level.tint.opacity(0.15) : .clear, radius: 14, y: 6)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func fieldRow(label: LocalizedStringKey, items: [LocalizedStringKey], systemImage: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.pbOverline)
                .tracking(0.8)
                .textCase(.uppercase)
                .foregroundStyle(tint)
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    Tag(item, systemImage: systemImage, tint: tint == Palette.inkSoft ? Palette.inkSoft : tint,
                        fill: tint == Palette.inkSoft ? Palette.sunk : tint.opacity(0.12))
                }
            }
        }
    }
}

// MARK: - İzin satırı

enum DevicePermission: CaseIterable {
    case bluetooth, notifications, camera

    var title: LocalizedStringKey {
        switch self {
        case .bluetooth: "Bluetooth"
        case .notifications: "Bildirimler"
        case .camera: "Kamera"
        }
    }

    var message: LocalizedStringKey {
        switch self {
        case .bluetooth: "Önünden geçtiğin vitrinin yayınını duyar. Telefonun kendisi hiçbir şey yayınlamaz."
        case .notifications: "Bir vitrinin önüne geldiğinde ve sana özel teklif çıktığında haber verir."
        case .camera: "İsteğe bağlı: vitrin ekranındaki QR kodu okutarak bağlanmak için."
        }
    }

    var systemImage: String {
        switch self {
        case .bluetooth: "dot.radiowaves.left.and.right"
        case .notifications: "bell.badge.fill"
        case .camera: "qrcode.viewfinder"
        }
    }

    func state(in manager: PermissionsManager) -> PermissionState {
        switch self {
        case .bluetooth: manager.bluetooth
        case .notifications: manager.notifications
        case .camera: manager.camera
        }
    }

    func request(in manager: PermissionsManager) {
        switch self {
        case .bluetooth: manager.requestBluetooth()
        case .notifications: Task { await manager.requestNotifications() }
        case .camera: Task { await manager.requestCamera() }
        }
    }
}

extension PermissionState {
    var label: LocalizedStringKey {
        switch self {
        case .notDetermined: "Sorulmadı"
        case .granted: "Açık"
        case .denied: "Reddedildi"
        case .restricted: "Kısıtlı"
        case .unsupported: "Desteklenmiyor"
        case .off: "Kapalı"
        }
    }

    var color: Color {
        switch self {
        case .granted: Palette.mint
        case .denied, .restricted: Palette.berry
        case .off, .unsupported: Palette.sun
        case .notDetermined: Palette.inkFaint
        }
    }
}

struct PermissionRow: View {
    let permission: DevicePermission
    @Environment(PermissionsManager.self) private var permissions

    var body: some View {
        let state = permission.state(in: permissions)
        HStack(alignment: .top, spacing: 14) {
            IconTile(systemName: permission.systemImage,
                     tint: state == .granted ? .white : Palette.primary,
                     background: state == .granted ? Palette.mint : Palette.primarySoft,
                     size: 42)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(permission.title)
                        .font(.pbHeadline)
                        .foregroundStyle(Palette.ink)
                    Spacer(minLength: 4)
                    HStack(spacing: 5) {
                        Circle().fill(state.color).frame(width: 7, height: 7)
                        Text(state.label)
                            .font(.pbCaption)
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
                Text(permission.message)
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if let action = actionTitle(for: state) {
                    Button(action) { permission.request(in: permissions) }
                        .buttonStyle(.pb(state == .notDetermined ? .secondary : .outline, compact: true))
                        .padding(.top, 6)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func actionTitle(for state: PermissionState) -> LocalizedStringKey? {
        switch state {
        case .notDetermined: "İzin ver"
        case .denied, .restricted: "Ayarlarda aç"
        default: nil
        }
    }
}
