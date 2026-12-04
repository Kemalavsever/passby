import SwiftUI

/// Uygulama akışı: açılış → tanıtım → kayıt/giriş → kurulum → ana sekmeler.
struct RootView: View {
    private enum Phase: Hashable { case splash, onboarding, auth, setup, main }

    @Environment(AppSession.self) private var session
    @Environment(PermissionsManager.self) private var permissions
    @AppStorage("pb.onboarded") private var onboarded = false
    @State private var splashDone = false

    private var phase: Phase {
        if !splashDone { return .splash }
        if !onboarded { return .onboarding }
        guard let account = session.account else { return .auth }
        return account.hasCompletedSetup ? .main : .setup
    }

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()
            switch phase {
            case .splash:
                SplashView { splashDone = true }
                    .transition(.opacity)
            case .onboarding:
                OnboardingView { onboarded = true }
                    .transition(.opacity)
            case .auth:
                AuthView()
                    .transition(.opacity)
            case .setup:
                if let account = session.account {
                    SetupFlowView(account: account)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            case .main:
                if let account = session.account {
                    MainTabView(account: account)
                        .id(account.id)
                        .transition(.opacity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.35), value: phase)
        .onAppear {
            // Sistem izinleri değiştikçe izin geçmişine yaz.
            permissions.onChange = { kind, state in
                guard state != .notDetermined else { return }
                session.logConsent(kind, state.rawValue)
            }
        }
    }
}
