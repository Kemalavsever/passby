import SwiftData
import SwiftUI

struct AuthView: View {
    enum Mode: Hashable { case signUp, logIn }
    private enum Field: Hashable { case name, email, password }

    @Environment(AppSession.self) private var session
    @Query private var existingAccounts: [Account]
    @State private var mode: Mode = .signUp
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isWorking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                SegmentedPills(options: [(Mode.signUp, "Kayıt ol"), (Mode.logIn, "Giriş yap")], selection: $mode)
                fields
                if let errorMessage {
                    Label {
                        Text(verbatim: errorMessage)
                    } icon: {
                        Image(systemName: "exclamationmark.circle.fill")
                    }
                    .font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(Palette.berry)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                Button(action: submit) {
                    HStack(spacing: 10) {
                        if isWorking { ProgressView().tint(.white) }
                        Text(mode == .signUp ? "Hesabımı oluştur" : "Giriş yap")
                    }
                }
                .buttonStyle(.pb(.primary))
                .disabled(isWorking || !canSubmit)

                privacyNote
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 40)
            .animation(.snappy, value: mode)
            .animation(.snappy, value: errorMessage)
        }
        .scrollDismissesKeyboard(.interactively)
        .pbScreenBackground()
        .onChange(of: mode) { errorMessage = nil }
        .onAppear {
            // Bu cihazda daha önce hesap açıldıysa doğrudan girişle başla.
            if !existingAccounts.isEmpty { mode = .logIn }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            PassbyMark(size: 56)
            Text(mode == .signUp ? "Hesabını oluştur" : "Tekrar hoş geldin")
                .font(.pbDisplay(30))
                .foregroundStyle(Palette.ink)
                .contentTransition(.opacity)
            Text(mode == .signUp
                 ? "Tercihlerin, kuponların ve izin geçmişin hesabında güvenle saklansın."
                 : "Kaldığın yerden devam et; kuponların seni bekliyor.")
                .font(.pbCallout)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 12)
    }

    private var fields: some View {
        VStack(spacing: 12) {
            if mode == .signUp {
                PBTextField(title: "Ad soyad", systemImage: "person", text: $name,
                            contentType: .name, capitalization: .words)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            PBTextField(title: "E-posta", systemImage: "envelope", text: $email,
                        contentType: .emailAddress, keyboard: .emailAddress)
            PBTextField(title: "Şifre", systemImage: "lock", text: $password, isSecure: true,
                        contentType: mode == .signUp ? .newPassword : .password,
                        submitLabel: .go, onSubmit: submit)
            if mode == .signUp {
                PasswordStrengthMeter(strength: AuthValidator.strength(password))
                    .transition(.opacity)
            }
        }
    }

    private var privacyNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield.fill")
                .foregroundStyle(Palette.mint)
            Text("Şifren bu cihazda PBKDF2 ile özetlenip Keychain'de saklanır; hiçbir sunucuya gönderilmez.")
                .font(.pbFootnote)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.mintSoft.opacity(0.6)))
    }

    private var canSubmit: Bool {
        !email.isEmpty && !password.isEmpty && (mode == .logIn || !name.isEmpty)
    }

    private func submit() {
        guard canSubmit, !isWorking else { return }
        isWorking = true
        errorMessage = nil
        Task {
            do {
                if mode == .signUp {
                    try await session.signUp(name: name, email: email, password: password)
                } else {
                    try await session.logIn(email: email, password: password)
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }
}

private struct PasswordStrengthMeter: View {
    let strength: Int

    private var color: Color {
        switch strength {
        case 3: Palette.mint
        case 2: Palette.sun
        default: Palette.berry
        }
    }

    private var label: LocalizedStringKey {
        switch strength {
        case 0: "En az 8 karakter, harf ve rakam"
        case 1: "Zayıf şifre"
        case 2: "İyi şifre"
        default: "Güçlü şifre"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(1...3, id: \.self) { level in
                    Capsule()
                        .fill(level <= strength ? color : Palette.line)
                        .frame(height: 5)
                }
            }
            .frame(width: 96)
            Text(label)
                .font(.pbCaption)
                .foregroundStyle(strength == 0 ? Palette.inkSoft : (strength == 2 ? Palette.sunDeep : color))
            Spacer()
        }
        .padding(.horizontal, 4)
        .animation(.snappy, value: strength)
    }
}

#Preview {
    AuthView()
}
