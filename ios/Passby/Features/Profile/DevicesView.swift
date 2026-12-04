import SwiftUI
import UIKit

/// Cihazlarım: Passby hesabına bağlı cihazlar. Bilgisayar, Passby Web'deki QR okutularak eklenir.
struct DevicesView: View {
    let account: Account

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Bu cihaz")
                    HStack(spacing: 14) {
                        IconTile(systemName: "iphone", tint: .white, background: Palette.primary, size: 44)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: UIDevice.current.model)
                                .font(.pbHeadline)
                                .foregroundStyle(Palette.ink)
                            Text("Son giriş: \(account.lastLoginAt.formatted(.relative(presentation: .named)))")
                                .font(.pbFootnote)
                                .foregroundStyle(Palette.inkSoft)
                        }
                        Spacer()
                        Tag("Bu cihaz", tint: Palette.mint, fill: Palette.mintSoft)
                    }
                    .pbCard()
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Bilgisayarlar", subtitle: "Teklif akışın ve cüzdanın bağlı bilgisayarda da görünür.")
                    EmptyState(systemImage: "laptopcomputer", title: "Bağlı bilgisayar yok",
                               message: "Bilgisayarında Passby Web'i açıp ekrandaki QR'ı telefonunla okuttuğunda burada görünür. Bağlantıyı istediğin an buradan kaldırırsın.")
                        .pbCard()
                }

                Label(account.offersOnComputer
                      ? "Bilgisayarda teklif göstermek açık. Reklam tercihlerinden kapatabilirsin."
                      : "Bilgisayarda teklif göstermek kapalı. Reklam tercihlerinden açabilirsin.",
                      systemImage: "megaphone.fill")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            .padding(20)
        }
        .pbScreenBackground()
        .navigationTitle(Text("Cihazlarım"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
