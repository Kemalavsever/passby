import Foundation
import Observation
import SwiftData

enum AuthError: LocalizedError, Equatable {
    case invalidName, invalidEmail, weakPassword, emailTaken, wrongCredentials, locked(Int), storage

    var errorDescription: String? {
        switch self {
        case .invalidName: String(localized: "Adını ve soyadını yaz (en az 2 harf).")
        case .invalidEmail: String(localized: "Geçerli bir e-posta adresi gir.")
        case .weakPassword: String(localized: "Şifre en az 8 karakter olmalı; harf ve rakam içermeli.")
        case .emailTaken: String(localized: "Bu e-posta ile kayıtlı bir hesap zaten var.")
        case .wrongCredentials: String(localized: "E-posta veya şifre hatalı.")
        case .locked(let seconds): String(localized: "Çok fazla hatalı deneme. \(seconds) saniye sonra tekrar dene.")
        case .storage: String(localized: "Hesap bilgileri güvenli alana kaydedilemedi.")
        }
    }
}

enum AuthValidator {
    static func normalize(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func isValidEmail(_ email: String) -> Bool {
        email.range(of: #"^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$"#, options: .regularExpression) != nil
    }

    static func isValidName(_ name: String) -> Bool {
        name.trimmingCharacters(in: .whitespaces).count >= 2
    }

    static func isAcceptable(_ password: String) -> Bool {
        password.count >= 8
            && password.rangeOfCharacter(from: .letters) != nil
            && password.rangeOfCharacter(from: .decimalDigits) != nil
    }

    /// 0 = boş, 1 = zayıf, 2 = iyi, 3 = güçlü
    static func strength(_ password: String) -> Int {
        guard !password.isEmpty else { return 0 }
        guard isAcceptable(password) else { return 1 }
        let hasSymbol = password.rangeOfCharacter(from: CharacterSet.alphanumerics.inverted) != nil
        let mixedCase = password != password.lowercased() && password != password.uppercased()
        return (hasSymbol || mixedCase) && password.count >= 10 ? 3 : 2
    }
}

/// Oturum ve hesap yönetimi. Tüm yazma işlemleri buradan geçer.
@Observable
final class AppSession {
    private(set) var account: Account?
    let context: ModelContext

    private var failedAttempts = 0
    private var lockedUntil: Date?
    private static let sessionKey = "pb.session.accountId"

    init(context: ModelContext) {
        self.context = context
        if let raw = UserDefaults.standard.string(forKey: Self.sessionKey), let id = UUID(uuidString: raw) {
            account = fetchAccount(id: id)
        }
    }

    // MARK: Kimlik doğrulama

    func signUp(name rawName: String, email rawEmail: String, password: String) async throws {
        let email = AuthValidator.normalize(rawEmail)
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AuthValidator.isValidName(name) else { throw AuthError.invalidName }
        guard AuthValidator.isValidEmail(email) else { throw AuthError.invalidEmail }
        guard AuthValidator.isAcceptable(password) else { throw AuthError.weakPassword }
        guard fetchAccount(email: email) == nil else { throw AuthError.emailTaken }

        let record = await Task.detached(priority: .userInitiated) {
            PasswordHasher.makeRecord(password: password)
        }.value
        do {
            try KeychainStore.save(try JSONEncoder().encode(record), account: email)
        } catch {
            throw AuthError.storage
        }

        let account = Account(email: email, fullName: name)
        context.insert(account)
        SeedData.populate(account, in: context)
        save()
        begin(account)
    }

    func logIn(email rawEmail: String, password: String) async throws {
        if let lockedUntil, lockedUntil > .now {
            throw AuthError.locked(Int(lockedUntil.timeIntervalSinceNow.rounded(.up)))
        }
        let email = AuthValidator.normalize(rawEmail)
        guard let account = fetchAccount(email: email),
              let data = KeychainStore.read(account: email),
              let record = try? JSONDecoder().decode(PasswordHasher.Record.self, from: data)
        else {
            registerFailure()
            throw AuthError.wrongCredentials
        }
        let isValid = await Task.detached(priority: .userInitiated) {
            PasswordHasher.verify(password, against: record)
        }.value
        guard isValid else {
            registerFailure()
            throw AuthError.wrongCredentials
        }
        failedAttempts = 0
        account.lastLoginAt = .now
        save()
        begin(account)
    }

    func logOut() {
        UserDefaults.standard.removeObject(forKey: Self.sessionKey)
        account = nil
    }

    /// Hesabı ve ona bağlı tüm verileri (SwiftData + Keychain) kalıcı olarak siler.
    func deleteAccount() {
        guard let account else { return }
        KeychainStore.delete(account: account.email)
        context.delete(account)
        save()
        logOut()
    }

    // MARK: Kayıt yardımcıları

    /// İzin geçmişine yeni satır ekler (aynı değer arka arkaya tekrar yazılmaz).
    func logConsent(_ kind: ConsentKind, _ value: String) {
        guard let account else { return }
        let last = account.consents
            .filter { $0.kindRaw == kind.rawValue }
            .max { $0.date < $1.date }
        guard last?.value != value else { return }
        let record = ConsentRecord(kind: kind, value: value)
        context.insert(record)
        record.account = account
        save()
    }

    func recordActivity(_ kind: ActivityKind, store: String? = nil, look: String? = nil, points: Int = 0) {
        guard let account else { return }
        let event = ActivityEvent(kind: kind, storeId: store, lookId: look, points: points)
        context.insert(event)
        event.account = account
        account.points += points
        save()
    }

    /// Ürünü kaydeder ya da kayıttan çıkarır. Kaydetmek bir ilgi sinyalidir.
    func toggleSaved(_ look: Look) {
        guard let account else { return }
        if let index = account.savedLookIds.firstIndex(of: look.id) {
            account.savedLookIds.remove(at: index)
            save()
        } else {
            account.savedLookIds.append(look.id)
            recordActivity(.saved, store: look.store, look: look.id)
        }
    }

    func addCoupon(_ coupon: Coupon) {
        guard let account else { return }
        context.insert(coupon)
        coupon.account = account
        save()
    }

    func addReceipt(_ receipt: ShareReceipt) {
        guard let account else { return }
        context.insert(receipt)
        receipt.account = account
        save()
    }

    func save() {
        do { try context.save() } catch { print("SwiftData kayıt hatası: \(error)") }
    }

    // MARK: Özel

    private func begin(_ account: Account) {
        UserDefaults.standard.set(account.id.uuidString, forKey: Self.sessionKey)
        self.account = account
    }

    private func registerFailure() {
        failedAttempts += 1
        if failedAttempts >= 5 {
            lockedUntil = .now.addingTimeInterval(30)
            failedAttempts = 0
        }
    }

    private func fetchAccount(id: UUID) -> Account? {
        var descriptor = FetchDescriptor<Account>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    private func fetchAccount(email: String) -> Account? {
        var descriptor = FetchDescriptor<Account>(predicate: #Predicate { $0.email == email })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}
