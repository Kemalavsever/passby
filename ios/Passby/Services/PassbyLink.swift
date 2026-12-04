import Foundation

/// Vitrin ekranındaki QR kodun ya da elle yazılan kodun çözümü.
/// Biçimler: `passby://connect?s=<ekran>&t=<token>` ve vitrinin uygulamasız müşteri için gösterdiği
/// Passby Web adresi `http(s)://<vitrin>/w?s=<ekran>&t=<30 sn'lik QR imzası>` (uygulama varsa doğrudan uygulamayla bağlanır).
enum PassbyLink: Equatable {
    case screen(storeId: String, token: String?)

    static func parse(_ url: URL) -> PassbyLink? {
        let scheme = url.scheme?.lowercased()
        let isApp = scheme == "passby" && url.host()?.lowercased() == "connect"
        let isWeb = (scheme == "http" || scheme == "https") && url.path() == "/w"
        guard isApp || isWeb,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let screen = items.first(where: { $0.name == "s" })?.value
        else { return nil }
        return parse(code: screen).map { link in
            guard case .screen(let storeId, _) = link else { return link }
            return .screen(storeId: storeId, token: items.first { $0.name == "t" }?.value)
        }
    }

    /// QR'dan okunan metin ya da ekranda yazan kod ("KAVAK", "kavak", "passby://connect?…").
    static func parse(code raw: String) -> PassbyLink? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if ["passby://", "http://", "https://"].contains(where: text.lowercased().hasPrefix), let url = URL(string: text) {
            return parse(url)
        }
        let id = text.lowercased()
        guard Catalog.shared.store(id) != nil else { return nil }
        return .screen(storeId: id, token: nil)
    }
}
