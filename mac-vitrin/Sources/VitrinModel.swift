import AppKit
import Foundation
import Observation

struct StoreInfo: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let accent: String
}

private struct CatalogDTO: Decodable { let stores: [StoreInfo] }
private struct SecretDTO: Decodable {
    let secret: String
    let port: Int
    let lan: String?
}

/// Vitrin bilgisayarının durumu: yerel vitrin sunucusu, seçili mağaza ve Bluetooth yayını.
@MainActor
@Observable
final class VitrinModel {
    enum ServerState: Equatable {
        case checking, starting, online, offline(String)
    }

    private(set) var server: ServerState = .checking
    private(set) var stores: [StoreInfo] = []
    /// Telefonun bağlanacağı, aynı Wi‑Fi'daki adres (ör. http://192.168.1.20:8787).
    private(set) var lanURL: String?
    /// Telefon vitrini ele geçirdiğinde artar; pencere öne gelip tam ekrana geçer (TV gibi).
    private(set) var takeoverCount = 0
    private(set) var sessionActive = false
    let beacon = LinkBeacon()

    var storeId: String {
        didSet {
            UserDefaults.standard.set(storeId, forKey: "store")
            configureBeacon()
            watchSessions()
        }
    }

    @ObservationIgnored private var secret: String?
    @ObservationIgnored private var serverProcess: Process?
    @ObservationIgnored private var watcher: Task<Void, Never>?
    /// Vitrin uygulaması açıkken ekran uykuya geçmez.
    @ObservationIgnored private let awake = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Passby vitrin ekranı")
    @ObservationIgnored private let local = URL(string: "http://localhost:8787")!

    init() {
        storeId = UserDefaults.standard.string(forKey: "store") ?? "kavak"
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.serverProcess?.terminate() }
        }
    }

    var displayURL: URL { local.appending(path: "/").appending(queryItems: [URLQueryItem(name: "store", value: storeId)]) }
    var currentStore: StoreInfo? { stores.first { $0.id == storeId } }

    func start() async {
        server = .checking
        if await !isHealthy() {
            launchServer()
            var attempts = 0
            while attempts < 20, await !isHealthy() {
                attempts += 1
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
        guard await isHealthy() else {
            server = .offline(String(localized: "Vitrin sunucusu başlatılamadı. Terminalde: node display/server.mjs"))
            return
        }
        do {
            let (catalogData, _) = try await URLSession.shared.data(from: local.appending(path: "catalog.json"))
            stores = try JSONDecoder().decode(CatalogDTO.self, from: catalogData).stores
            let (secretData, _) = try await URLSession.shared.data(from: local.appending(path: "api/link-secret"))
            let dto = try JSONDecoder().decode(SecretDTO.self, from: secretData)
            secret = dto.secret
            lanURL = dto.lan.map { "http://\($0):\(dto.port)" }
            server = .online
            configureBeacon()
            beacon.start()
            watchSessions()
        } catch {
            server = .offline(error.localizedDescription)
        }
    }

    /// Vitrin ekranıyla aynı olay akışını (SSE) dinler: telefon ele geçirince haber verir.
    private func watchSessions() {
        watcher?.cancel()
        let url = local.appending(path: "events").appending(queryItems: [URLQueryItem(name: "store", value: storeId)])
        watcher = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let (bytes, _) = try await URLSession.shared.bytes(from: url)
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data: "),
                              let data = line.dropFirst(6).data(using: .utf8),
                              let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                              let type = event["type"] as? String else { continue }
                        self?.handle(type)
                    }
                } catch {}
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func handle(_ type: String) {
        switch type {
        case "takeover":
            sessionActive = true
            takeoverCount += 1
        case "state":
            sessionActive = true
        case "idle", "end":
            sessionActive = false
        default:
            break
        }
    }

    private func configureBeacon() {
        guard let secret, let store = currentStore else { return }
        beacon.configure(storeId: store.id, storeName: store.name, url: lanURL ?? local.absoluteString, secret: secret)
    }

    private func isHealthy() async -> Bool {
        var request = URLRequest(url: local.appending(path: "api/health"))
        request.timeoutInterval = 1
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    /// Sunucu çalışmıyorsa depodaki display/server.mjs'i bu uygulama başlatır (yolları build.sh yazar).
    private func launchServer() {
        guard serverProcess == nil,
              let repo = Bundle.main.object(forInfoDictionaryKey: "PassbyRepoPath") as? String,
              let node = Bundle.main.object(forInfoDictionaryKey: "PassbyNodePath") as? String,
              FileManager.default.isExecutableFile(atPath: node)
        else { return }
        server = .starting
        let process = Process()
        process.executableURL = URL(fileURLWithPath: node)
        process.arguments = ["display/server.mjs"]
        process.currentDirectoryURL = URL(fileURLWithPath: repo)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            serverProcess = process
        } catch {
            server = .offline(error.localizedDescription)
        }
    }
}
