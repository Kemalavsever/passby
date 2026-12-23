import SwiftUI
import UIKit

struct MainTabView: View {
    enum Tab: Hashable { case discover, wallet, profile }

    @Bindable var account: Account
    @Environment(AppSession.self) private var session
    @Environment(ProximityEngine.self) private var proximity
    @Environment(DisplayLink.self) private var display
    @Environment(NotificationService.self) private var notifications

    @State private var tab: Tab = .discover
    @State private var banner: Store?
    @State private var liveStore: Store?
    @State private var incognitoBlockedStore: Store?

    @State private var automaticScreen: LinkedScreen?

    private var enrolledScreen: LinkedScreen? {
        guard proximity.source == .bluetooth, let store = proximity.nearbyStoreId,
              let screen = proximity.scanner.screen(for: store), screen.url != nil,
              screen.id == account.automaticScreenID else { return nil }
        return screen
    }

    private var expiringCount: Int {
        account.coupons.filter(\.isExpiringSoon).count
    }

    var body: some View {
        TabView(selection: $tab) {
            DiscoverView(account: account, onTakeover: startTakeover, onProfile: { tab = .profile }, onWallet: { tab = .wallet })
                .tabItem { Label("Keşfet", systemImage: "dot.radiowaves.left.and.right") }
                .tag(Tab.discover)
            WalletView(account: account)
                .tabItem { Label("Cüzdan", systemImage: "ticket.fill") }
                .badge(expiringCount)
                .tag(Tab.wallet)
            ProfileView(account: account)
                .tabItem { Label("Profil", systemImage: "person.crop.circle.fill") }
                .tag(Tab.profile)
        }
        .overlay(alignment: .top) {
            if let banner {
                InAppBanner(store: banner) {
                    self.banner = nil
                    tab = .discover
                    startTakeover(banner)
                } onDismiss: {
                    self.banner = nil
                }
                .padding(.horizontal, 12)
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.45, bounce: 0.25), value: banner?.id)
        .fullScreenCover(item: $liveStore) { store in
            LiveSessionView(store: store, account: account, automaticScreen: automaticScreen)
        }
        .alert("Görünmez moddasın", isPresented: Binding(
            get: { incognitoBlockedStore != nil },
            set: { if !$0 { incognitoBlockedStore = nil } }
        ), presenting: incognitoBlockedStore) { store in
            Button("Görünür ol ve bağlan") {
                account.incognito = false
                session.logConsent(.incognito, "off")
                liveStore = store
            }
            Button("Vazgeç", role: .cancel) {}
        } message: { _ in
            Text("Görünmez moddayken hiçbir vitrine veri gönderilmez.")
        }
        .onAppear(perform: configure)
        .onOpenURL { url in
            // Vitrin ekranındaki QR, telefonun kendi kamerasıyla okutulursa buraya gelir.
            guard case .screen(let storeId, _) = PassbyLink.parse(url), let store = Catalog.shared.store(storeId) else { return }
            tab = .discover
            startTakeover(store)
        }
        .onChange(of: account.demoMode) {
            proximity.stop()
            proximity.start(demo: account.demoMode)
        }
        .onChange(of: proximity.nearbyStoreId) {
            // Bluetooth ile bulunan vitrinin sunucusuna geç; yerel ağ izni de bağlanmadan önce sorulmuş olur.
            guard let id = proximity.nearbyStoreId, let url = proximity.screenURL(for: id), url != display.serverURL else { return }
            display.serverURL = url
            Task { await display.checkHealth() }
        }
        .onChange(of: enrolledScreen?.id) {
            guard let screen = enrolledScreen, let id = screen.storeId, let store = Catalog.shared.store(id),
                  UIApplication.shared.applicationState == .active, !account.incognito, liveStore == nil else { return }
            banner = nil
            automaticScreen = screen
            liveStore = store
        }
        .onChange(of: liveStore) {
            if liveStore == nil { automaticScreen = nil }
            proximity.hold(liveStore != nil)
        }
        .onChange(of: notifications.pendingStoreId) {
            guard let id = notifications.pendingStoreId, let store = Catalog.shared.store(id) else { return }
            notifications.pendingStoreId = nil
            tab = .discover
            startTakeover(store)
        }
    }

    private func configure() {
        proximity.onEnter = { store in
            session.recordActivity(.nearby, store: store.id)
            guard !account.incognito else { return }
            if UIApplication.shared.applicationState == .active {
                banner = store
                Task {
                    try? await Task.sleep(for: .seconds(8))
                    if banner?.id == store.id { banner = nil }
                }
            } else if OfferFeed.canNotify(account) {
                // Sistem bildirimi bir teklif kanalıdır: kullanıcının kanal ve sıklık tercihine uyar.
                notifications.notifyNearby(store)
                session.recordActivity(.offerNotified, store: store.id)
            }
        }
        if !proximity.isRunning {
            proximity.start(demo: account.demoMode)
        }
        display.startDiscovery()
        Task { await display.checkHealth() }
    }

    private func startTakeover(_ store: Store) {
        if account.incognito {
            incognitoBlockedStore = store
        } else {
            liveStore = store
        }
    }
}

/// Uygulama açıkken yukarıdan kayan yakınlık bildirimi.
struct InAppBanner: View {
    let store: Store
    var onOpen: () -> Void
    var onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            StoreBadge(store: store, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(store.name) önündesin")
                    .font(.system(.subheadline, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                Text("Vitrine bak, sana özel %\(store.offer.percent) indirimi yakala!")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            Button("Bağlan", action: onOpen)
                .buttonStyle(.pb(.primary, compact: true))
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Palette.surface)
                .shadow(color: Palette.ink.opacity(0.14), radius: 20, y: 10)
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.primarySoft, lineWidth: 1.5))
        .gesture(DragGesture(minimumDistance: 10).onEnded { value in
            if value.translation.height < -15 { onDismiss() }
        })
        .sensoryFeedback(.impact(weight: .medium), trigger: store.id)
    }
}
