import SwiftUI

/// Profil sekmesi: kim olduğun, tarzın ve tüm gizlilik/reklam kontrolleri tek yerde.
struct ProfileView: View {
    @Bindable var account: Account
    @Environment(PermissionsManager.self) private var permissions

    private var styleCompletion: String {
        let percent = Int((account.style?.completion ?? 0) * 100)
        return AppLanguage.isEnglish ? "\(percent)%" : "%\(percent)"
    }

    private var visitedStores: Int {
        Set(account.events.filter { $0.kind == .takeover }.compactMap(\.storeId)).count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ScreenHeader(overline: "Hesabın", title: "Profil")
                    identityCard

                    group {
                        NavigationLink {
                            StyleProfileView(account: account)
                        } label: {
                            ProfileRow(systemImage: "hanger", title: "Tarzım",
                                       detail: Text(verbatim: styleCompletion))
                        }
                    }

                    group {
                        NavigationLink {
                            PrivacyView(account: account)
                        } label: {
                            ProfileRow(systemImage: "lock.shield.fill", title: "Gizlilik & Bağlantı",
                                       detail: account.incognito ? Text("Görünmez") : Text(account.shareLevel.shortTitle),
                                       tint: Palette.mint)
                        }
                        divider
                        NavigationLink {
                            AdPreferencesView(account: account)
                        } label: {
                            ProfileRow(systemImage: "megaphone.fill", title: "Reklam tercihleri",
                                       detail: account.personalizedOffers ? Text("Kişisel") : Text("Yalnızca tarz"))
                        }
                        divider
                        NavigationLink {
                            DevicesView(account: account)
                        } label: {
                            ProfileRow(systemImage: "laptopcomputer.and.iphone", title: "Cihazlarım",
                                       detail: Text(verbatim: "1"))
                        }
                    }

                    group {
                        NavigationLink {
                            AccountView(account: account)
                        } label: {
                            ProfileRow(systemImage: "person.crop.circle", title: "Hesap", tint: Palette.inkSoft)
                        }
                        divider
                        NavigationLink {
                            PresentationView(account: account)
                        } label: {
                            ProfileRow(systemImage: "play.rectangle.fill", title: "Sunum", tint: Palette.sunDeep)
                        }
                    }

                    VStack(spacing: 6) {
                        PassbyWordmark(size: 16)
                        Text("Sürüm 2.0 · Akıllı vitrin prototipi")
                            .font(.pbCaption)
                            .foregroundStyle(Palette.inkFaint)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .pbScreenBackground()
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var identityCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Text(verbatim: account.initials)
                    .font(.system(size: 22, weight: .black).width(.expanded))
                    .foregroundStyle(.white)
                    .frame(width: 62, height: 62)
                    .background(Circle().fill(Palette.signature))
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: account.fullName)
                        .font(.pbTitle3)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(verbatim: account.email)
                        .font(.pbFootnote)
                        .foregroundStyle(Palette.inkSoft)
                        .lineLimit(1)
                    Tag(RewardLevel.name(for: account.points), systemImage: "star.fill", tint: Palette.sunDeep, fill: Palette.sunSoft)
                        .padding(.top, 2)
                }
            }
            HStack(spacing: 10) {
                stat(value: account.points.formatted(), label: "Puan")
                stat(value: "\(account.coupons.filter(\.isActive).count)", label: "Aktif kupon")
                stat(value: "\(visitedStores)", label: "Vitrin")
                stat(value: "\(account.savedLookIds.count)", label: "Kaydedilen")
            }
        }
        .pbCard()
    }

    private func stat(value: String, label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: value)
                .font(.pbNumber(18, weight: .bold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.pbCaption)
                .foregroundStyle(Palette.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .buttonStyle(.plain)
            .pbCard(padding: 6)
    }

    private var divider: some View {
        Divider().overlay(Palette.line).padding(.leading, 58)
    }
}

/// Profil ve hesap listelerindeki satır.
struct ProfileRow: View {
    let systemImage: String
    let title: LocalizedStringKey
    var detail: Text?
    var tint: Color = Palette.primary

    var body: some View {
        HStack(spacing: 12) {
            IconTile(systemName: systemImage, tint: tint, background: tint.opacity(0.14), size: 38)
            Text(title)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(Palette.ink)
            Spacer()
            if let detail {
                detail
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.inkFaint)
        }
        .padding(10)
        .contentShape(Rectangle())
    }
}
