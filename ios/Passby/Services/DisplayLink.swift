import AVFoundation
import Foundation
import Network
import Observation

/// Bonjour ile bulunan bir vitrin ekranı.
struct DiscoveredDisplay: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL?
}

enum DisplayHealth: Equatable {
    case unknown, checking, online(String), offline
}

struct TakeoverResponse: Decodable {
    let cameraKey: String?
    let sessionId: String
    let looks: [RankedLook]
    /// "bluetooth": sunucu el sıkışma imzasını doğruladı.
    let verified: String?
}

struct CouponDTO: Decodable {
    let code: String
    let storeId: String
    let kind: String
    let value: Int
    let prizeId: String
    let expiresAtMs: Double
}

struct ActionResponse: Decodable {
    let ok: Bool
    let index: Int?
    let tryOn: Bool?
    let prizeIndex: Int?
    let coupon: CouponDTO?
    let mirror: MirrorState?
}

private struct ActionRequest: Encodable {
    let sessionId: String
    let action: String
    var args: [String: String]?
}

// MARK: - Canlı Ayna (vitrin kamerası + marka kombinleri)

struct MirrorItem: Decodable, Hashable, Identifiable {
    let id: String
    let slot: String
    let title: String
    let price: Double
    let compareAt: Double?
    let thumb: String
    let url: String
}

struct MirrorPiece: Decodable, Hashable {
    let slot: String
    let label: LocalizedText
    /// Aynada üzerine giydiriliyor mu (aksesuarlar yalnızca listede)?
    let render: Bool
    let item: MirrorItem
}

struct MirrorState: Decodable, Equatable {
    let on: Bool
    let brandId: String?
    let brand: String
    let comboId: String?
    let title: LocalizedText?
    let pieces: [MirrorPiece]
    let total: Double
    let snapshotRev: Int
}

struct MirrorCombo: Decodable, Identifiable, Hashable {
    let id: String
    let title: LocalizedText
    let subtitle: LocalizedText
}

struct MirrorBrand: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let gender: LocalizedText
    let combos: [MirrorCombo]
}

private struct MirrorBrandsDTO: Decodable {
    let brands: [MirrorBrand]
}

private struct HealthDTO: Decodable {
    let ok: Bool
    let name: String
}

/// Telefon ↔ vitrin ekranı bağlantısı (Wi‑Fi üzerinden HTTP).
/// Vitrinler `_passby._tcp` Bonjour servisi olarak yayın yapar; TXT kaydında `url` bulunur.
@Observable
final class DisplayLink {
    static let defaultURL = "http://localhost:8787"
    private static let urlKey = "pb.display.url"

    var serverURL: String {
        didSet { UserDefaults.standard.set(serverURL, forKey: Self.urlKey) }
    }

    private(set) var discovered: [DiscoveredDisplay] = []
    private(set) var health: DisplayHealth = .unknown

    @ObservationIgnored private var browser: NWBrowser?

    init() {
        serverURL = UserDefaults.standard.string(forKey: Self.urlKey) ?? Self.defaultURL
    }

    var baseURL: URL? {
        URL(string: serverURL.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    var isOnline: Bool {
        if case .online = health { return true }
        return false
    }

    // MARK: Keşif

    func startDiscovery() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: "_passby._tcp", domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let displays = results.compactMap { result -> DiscoveredDisplay? in
                guard case let .service(name, _, _, _) = result.endpoint else { return nil }
                var url: URL?
                if case let .bonjour(txt) = result.metadata, let value = txt.dictionary["url"] {
                    url = URL(string: value)
                }
                return DiscoveredDisplay(id: name, name: name, url: url)
            }
            Task { @MainActor in self?.updateDiscovered(displays) }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    private func updateDiscovered(_ displays: [DiscoveredDisplay]) {
        discovered = displays.sorted { $0.name < $1.name }
        // Elle girilen adres çalışmıyorsa bulunan ilk vitrine otomatik geç.
        if !isOnline, let first = discovered.first(where: { $0.url != nil }) {
            use(first)
        }
    }

    func use(_ display: DiscoveredDisplay) {
        guard let url = display.url else { return }
        serverURL = url.absoluteString
        Task { await checkHealth() }
    }

    func checkHealth() async {
        guard let base = baseURL else {
            health = .offline
            return
        }
        health = .checking
        var request = URLRequest(url: base.appending(path: "api/health"))
        request.timeoutInterval = 2.5
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                health = .offline
                return
            }
            health = .online(try JSONDecoder().decode(HealthDTO.self, from: data).name)
        } catch {
            health = .offline
        }
    }

    // MARK: Oturum

    private let camera = PhoneCamera()
    private var cameraKey: String?
    private var owner: String?
    private var cameraGeneration = UUID()
    var cameraError: String?
    private(set) var cameraActive = false

    func stopCamera() {
        cameraGeneration = UUID()
        cameraActive = false
        camera.stop()
    }

    func takeover(_ payload: TakeoverPayload) async throws -> TakeoverResponse {
        stopCamera()
        cameraError = nil
        let response: TakeoverResponse = try await post("api/takeover", body: payload)
        cameraKey = response.cameraKey
        owner = response.sessionId
        return response
    }

    func send(_ action: String, sessionId: String, args: [String: String]? = nil) async throws -> ActionResponse {
        var options = args ?? [:]
        let wantsCamera = action == "mirror.on" || (action == "tryon" && options["camera"] == "phone")
        if ["end", "spin", "mirror.off", "next", "prev", "tryon", "mirror.on"].contains(action) {
            stopCamera()
        }
        let token = cameraGeneration
        if wantsCamera {
            cameraError = nil
            guard owner == sessionId, cameraKey != nil else {
                cameraError = "Pi’deki PassBy sunucusunu güncelleyin."
                throw URLError(.unsupportedURL)
            }
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                cameraError = "Ayarlar → PassBy bölümünde kamera iznini açın."
                throw URLError(.noPermissionsToReadFile)
            }
            guard token == cameraGeneration else { throw CancellationError() }
            options["camera"] = "phone"
        }
        let response: ActionResponse = try await post("api/action", body: ActionRequest(sessionId: sessionId, action: action, args: options))
        if wantsCamera, token == cameraGeneration, response.mirror?.on == true,
           let baseURL, let cameraKey {
            cameraActive = true
            camera.start(base: baseURL, sessionID: sessionId, key: cameraKey) { [weak self] in
                Task { @MainActor in
                    guard let self, self.cameraGeneration == token else { return }
                    self.stopCamera()
                    self.cameraError = "Kamera bağlantısı kesildi. Aynayı kapatıp tekrar açın."
                }
            }
        }
        return response
    }

    /// Canlı Ayna markaları (Koton kadın, Kiğılı erkek) ve hazır kombinleri.
    func mirrorBrands() async throws -> [MirrorBrand] {
        guard let base = baseURL else { throw URLError(.badURL) }
        let (data, _) = try await URLSession.shared.data(from: base.appending(path: "api/brands"))
        return try JSONDecoder().decode(MirrorBrandsDTO.self, from: data).brands
    }

    func fitRequest(sessionId: String, method: String, itemId: String? = nil, provider: String = "local") async throws -> (Data, HTTPURLResponse) {
        guard let baseURL, let cameraKey, owner == sessionId else { throw URLError(.badURL) }
        let url = baseURL.appending(path: "api/fit").appending(queryItems: [URLQueryItem(name: "sessionId", value: sessionId)])
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = method
        request.setValue(cameraKey, forHTTPHeaderField: "X-Passby-Camera")
        if let itemId {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(["itemId": itemId, "provider": provider])
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }

    /// Vitrinin çektiği ayna fotoğrafı; hazır olana kadar (en fazla ~10 sn) bekler.
    func snapshot(sessionId: String, after rev: Int) async -> Data? {
        guard let base = baseURL else { return nil }
        let url = base.appending(path: "api/snapshot").appending(queryItems: [
            URLQueryItem(name: "sessionId", value: sessionId),
            URLQueryItem(name: "after", value: String(rev)),
        ])
        for _ in 0..<20 {
            var request = URLRequest(url: url)
            request.setValue(cameraKey, forHTTPHeaderField: "X-Passby-Camera")
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200 {
                return data
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
        return nil
    }

    private func post<Body: Encodable, Response: Decodable>(_ path: String, body: Body) async throws -> Response {
        guard let base = baseURL else { throw URLError(.badURL) }
        var request = URLRequest(url: base.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        request.timeoutInterval = 3
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(Response.self, from: data)
    }
}
