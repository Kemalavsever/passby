import SwiftUI
import UIKit

/// Hesap: dil, verilerimi dışa aktar, çıkış ve hesabı silme.
struct AccountView: View {
    let account: Account
    @Environment(AppSession.self) private var session
    @State private var exportURL: URL?
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 0) {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    } label: {
                        ProfileRow(systemImage: "globe", title: "Dil",
                                   detail: Text(verbatim: AppLanguage.isEnglish ? "English" : "Türkçe"))
                    }
                    Divider().overlay(Palette.line).padding(.leading, 58)
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            ProfileRow(systemImage: "square.and.arrow.up", title: "Verilerimi dışa aktar (JSON)")
                        }
                    }
                }
                .buttonStyle(.plain)
                .pbCard(padding: 6)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Üyelik: \(account.createdAt.formatted(.dateTime.month(.wide).year()))")
                    Text("Hesabın, tercihlerin ve izin geçmişin yalnızca bu cihazda saklanır; şifren Keychain'de özet olarak durur.")
                }
                .font(.pbFootnote)
                .foregroundStyle(Palette.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)

                VStack(spacing: 10) {
                    Button("Çıkış yap") { session.logOut() }
                        .buttonStyle(.pb(.outline))
                    Button("Hesabımı ve verilerimi sil") { confirmDelete = true }
                        .buttonStyle(.pb(.danger))
                }
            }
            .padding(20)
        }
        .pbScreenBackground()
        .navigationTitle(Text("Hesap"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Hesabın kalıcı olarak silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Hesabı sil", role: .destructive) { session.deleteAccount() }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Profilin, kuponların, izin geçmişin ve Keychain'deki şifre özetin bu cihazdan silinir. Bu işlem geri alınamaz.")
        }
        .task { exportURL = try? DataExporter.export(account) }
    }
}
