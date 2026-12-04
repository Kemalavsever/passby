import Foundation
import Observation

/// Bir mağaza vitrininin kullanıcıya uzaklığı.
struct StoreSignal: Identifiable, Equatable {
    let id: String
    /// Metre
    var distance: Double
}

/// Yakınlık motoru. İki kaynak:
/// - `.bluetooth`: vitrin ekranının (Mac uygulaması / Android TV) kendi Bluetooth yayını — Passby Link.
/// - `.simulation`: caddede yürüyüş simülasyonu (simülatör ve sunum için "Demo yürüyüşü").
@Observable
final class ProximityEngine {
    enum Source: Equatable { case simulation, bluetooth }

    private(set) var source: Source = .simulation
    private(set) var signals: [StoreSignal] = []
    private(set) var nearbyStoreId: String?
    private(set) var isRunning = false

    // Simülasyon durumu
    private(set) var walkerX: Double = 12
    private(set) var direction: Double = 1
    private(set) var isWalking = true
    private(set) var isHeld = false
    private(set) var dwellingUntil: Date?

    /// Kullanıcı bir vitrinin önüne geldiğinde (her geçişte bir kez) çağrılır.
    @ObservationIgnored var onEnter: ((Store) -> Void)?

    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var visited: Set<String> = []

    let scanner = LinkScanner()

    static let nearRadius: Double = 8
    static let leaveRadius: Double = 12
    static let radarRange: Double = 60
    /// Bluetooth'ta "önündesin" eşiği (≈ -65 dBm) ve titremeyi önleyen çıkış eşiği (≈ -70 dBm).
    static let bleNearRadius: Double = 2
    static let bleLeaveRadius: Double = 3.5

    /// Simülatörde Bluetooth olmadığı için her zaman demo yürüyüşü kullanılır.
    static var bluetoothAvailable: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        true
        #endif
    }
    /// Sunumda beklememek için hızlandırılmış yürüyüş (m/sn).
    static let walkingSpeed: Double = 3.2
    /// Bir vitrinin önünde durup bakma süresi.
    static let dwellTime: TimeInterval = 12

    private var catalog: Catalog { .shared }

    var isDwelling: Bool { (dwellingUntil ?? .distantPast) > .now }

    func start(demo: Bool) {
        if demo || !Self.bluetoothAvailable {
            startSimulation()
        } else {
            startBluetooth()
        }
        isRunning = true
    }

    func stop() {
        loop?.cancel()
        loop = nil
        scanner.stop()
        signals = []
        nearbyStoreId = nil
        visited.removeAll()
        isRunning = false
    }

    /// En yakın vitrin (radar menzilinde), "aranıyor" durumunda ipucu olarak gösterilir.
    var closestSignal: StoreSignal? {
        signals.filter { $0.distance <= Self.radarRange }.min { $0.distance < $1.distance }
    }

    /// Bluetooth ile bulunan vitrinin sunucu adresi (telefon buraya bağlanır).
    func screenURL(for storeId: String) -> String? {
        guard source == .bluetooth else { return nil }
        return scanner.screen(for: storeId)?.url
    }

    /// "Vitrini Ele Geçir" anında vitrinle el sıkışıp imzalı kanıt alır (yalnızca Bluetooth kaynağında).
    func linkProof(for storeId: String) async -> LinkProof? {
        guard source == .bluetooth, let screen = scanner.screen(for: storeId) else { return nil }
        return try? await scanner.requestProof(from: screen.id)
    }

    // MARK: Simülasyon kontrolleri

    func toggleWalking() {
        isWalking.toggle()
        if isWalking { dwellingUntil = nil }
    }

    /// Canlı vitrin oturumu sırasında yürüyüşü dondurur.
    func hold(_ held: Bool) {
        isHeld = held
        if !held { dwellingUntil = nil }
    }

    /// Yürüme yönündeki bir sonraki vitrinin hemen önüne atlar.
    func skipToNextStore() {
        let ahead = catalog.stores
            .filter { ($0.streetX - walkerX) * direction > Self.nearRadius }
            .min { abs($0.streetX - walkerX) < abs($1.streetX - walkerX) }
        if let ahead {
            walk(to: ahead.id)
        } else {
            direction *= -1
            visited.removeAll()
            skipToNextStore()
        }
    }

    /// Belirli bir mağazanın önüne yürür (radar'da noktaya dokununca).
    func walk(to storeId: String) {
        guard let store = catalog.store(storeId) else { return }
        if (store.streetX - walkerX) * direction < 0 { direction *= -1 }
        walkerX = min(max(store.streetX - 10 * direction, 0), catalog.street.length)
        visited.remove(storeId)
        nearbyStoreId = nil
        dwellingUntil = nil
        isWalking = true
        recompute()
    }

    // MARK: Simülasyon döngüsü

    private func startSimulation() {
        scanner.stop()
        source = .simulation
        recompute()
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                self?.tick(0.1)
            }
        }
    }

    private func tick(_ dt: Double) {
        guard source == .simulation else { return }
        if isWalking, !isHeld, !isDwelling {
            walkerX += Self.walkingSpeed * dt * direction
            let length = catalog.street.length
            if walkerX >= length {
                walkerX = length
                direction = -1
                visited.removeAll()
            } else if walkerX <= 0 {
                walkerX = 0
                direction = 1
                visited.removeAll()
            }
        }
        recompute()
    }

    private func recompute() {
        signals = catalog.stores.map { store in
            // Vitrinler kaldırımdan 5 m içeride.
            StoreSignal(id: store.id, distance: hypot(store.streetX - walkerX, 5))
        }
        updateNearby()
    }

    // MARK: Bluetooth

    private func startBluetooth() {
        loop?.cancel()
        loop = nil
        source = .bluetooth
        signals = []
        nearbyStoreId = nil
        scanner.onUpdate = { [weak self] in self?.applyScan() }
        scanner.start()
    }

    private func applyScan() {
        var strongest: [String: StoreSignal] = [:]
        for screen in scanner.screens.values {
            guard let storeId = screen.storeId else { continue }
            if let existing = strongest[storeId], existing.distance <= screen.distance { continue }
            strongest[storeId] = StoreSignal(id: storeId, distance: screen.distance)
        }
        signals = strongest.values.sorted { $0.distance < $1.distance }
        updateNearby()
    }

    private func updateNearby() {
        let near = source == .bluetooth ? Self.bleNearRadius : Self.nearRadius
        let leave = source == .bluetooth ? Self.bleLeaveRadius : Self.leaveRadius
        if let current = nearbyStoreId,
           let signal = signals.first(where: { $0.id == current }),
           signal.distance <= leave {
            return
        }
        guard let closest = signals.min(by: { $0.distance < $1.distance }), closest.distance <= near else {
            nearbyStoreId = nil
            if source == .bluetooth {
                // Gerçek dünyada vitrinden uzaklaşınca, bir sonraki gelişte yine haber verilsin.
                visited = visited.filter { id in signals.contains { $0.id == id && $0.distance <= leave } }
            }
            return
        }
        nearbyStoreId = closest.id
        guard !visited.contains(closest.id) else { return }
        visited.insert(closest.id)
        if source == .simulation { dwellingUntil = .now.addingTimeInterval(Self.dwellTime) }
        if let store = catalog.store(closest.id) { onEnter?(store) }
    }
}
