import CoreBluetooth
import Foundation
import Observation

/// Passby Link kimlikleri — mac-vitrin/Sources/LinkBeacon.swift ile aynı olmalı (bkz. shared/protocol.md).
enum PassbyLinkUUID {
    static let service = CBUUID(string: "66256FFD-679A-4727-B795-62FE8D73419D")
    static let info = CBUUID(string: "FCBFE2AF-D9CA-41F2-8CEE-C9AAE9998888")
    static let proof = CBUUID(string: "D63E1EBE-C4F6-4FB4-8D84-CAC8CF96D541")
}

/// Vitrin sunucusuna iletilen "şu an bu vitrinin önündeyim" kanıtı.
struct LinkProof: Encodable, Equatable {
    let nonce: String
    let proof: String
    var via = "bluetooth"
}

/// Bluetooth ile duyulan bir vitrin.
struct LinkedScreen: Identifiable, Equatable {
    let id: UUID
    var storeId: String?
    var name: String?
    /// Vitrin sunucusunun aynı Wi‑Fi'daki adresi (bilgi karakteristiğinden).
    var url: String?
    /// Yumuşatılmış sinyal gücü (dBm)
    var rssi: Double
    var lastSeen: Date

    /// Yaklaşık mesafe (m): 1 m'de -59 dBm, iç mekân yol kaybı üssü 2.
    var distance: Double { pow(10, (-59 - rssi) / 20) }
}

enum LinkError: Error { case unavailable, timeout, failed }

/// Telefon tarafı: Passby vitrinlerinin Bluetooth yayınını dinler. Telefon kendisi hiçbir şey yayınlamaz.
/// Yakındaki vitrine kısa süreliğine bağlanıp bilgisini okur; "Vitrini Ele Geçir"de taze bir nonce yazıp
/// vitrinin imzasını alır (el sıkışma).
@Observable
final class LinkScanner: NSObject {
    enum State: Equatable { case idle, scanning, unauthorized, poweredOff, unsupported }

    private(set) var state: State = .idle
    private(set) var screens: [UUID: LinkedScreen] = [:]

    @ObservationIgnored var onUpdate: (() -> Void)?
    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripherals: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var infoPending: Set<UUID> = []
    @ObservationIgnored private var nonces: [UUID: Data] = [:]
    @ObservationIgnored private var proofWaiters: [UUID: CheckedContinuation<LinkProof, Error>] = [:]
    @ObservationIgnored private var pruneTask: Task<Void, Never>?

    /// Bu süre boyunca duyulmayan vitrin listeden düşer.
    static let staleAfter: TimeInterval = 6

    func start() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        } else if central?.state == .poweredOn {
            scan()
        }
        pruneTask?.cancel()
        pruneTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                self?.prune()
            }
        }
    }

    func stop() {
        central?.stopScan()
        pruneTask?.cancel()
        pruneTask = nil
        screens.removeAll()
        state = .idle
        onUpdate?()
    }

    /// Bu mağazanın en güçlü duyulan vitrini.
    func screen(for storeId: String) -> LinkedScreen? {
        screens.values.filter { $0.storeId == storeId }.max { $0.rssi < $1.rssi }
    }

    /// El sıkışma: vitrine bağlan, taze nonce yaz, imzayı oku.
    func requestProof(from screenId: UUID) async throws -> LinkProof {
        guard let central, central.state == .poweredOn, let peripheral = peripherals[screenId] else { throw LinkError.unavailable }
        guard proofWaiters[screenId] == nil else { throw LinkError.unavailable }
        nonces[screenId] = Self.makeNonce()
        let timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            self?.finishProof(screenId, with: .failure(LinkError.timeout))
        }
        defer { timeout.cancel() }
        return try await withCheckedThrowingContinuation { continuation in
            proofWaiters[screenId] = continuation
            if peripheral.state == .connected, let characteristic = proofCharacteristic(of: peripheral) {
                writeNonce(to: peripheral, characteristic: characteristic)
            } else if peripheral.state == .disconnected {
                central.connect(peripheral)
            }
        }
    }

    // MARK: Yardımcılar

    /// 8 bayt zaman damgası (ms, big-endian) + 8 bayt rastgele.
    static func makeNonce(now: Date = .now) -> Data {
        var milliseconds = UInt64(now.timeIntervalSince1970 * 1000).bigEndian
        var data = Data(bytes: &milliseconds, count: 8)
        data.append(contentsOf: (0..<8).map { _ in UInt8.random(in: 0...255) })
        return data
    }

    /// Yayındaki ad "PB KAVAK" → "kavak"
    static func storeId(fromLocalName name: String?) -> String? {
        guard let name, name.hasPrefix("PB ") else { return nil }
        let id = name.dropFirst(3).lowercased()
        return Catalog.shared.store(id) != nil ? id : nil
    }

    private func scan() {
        state = .scanning
        central?.scanForPeripherals(withServices: [PassbyLinkUUID.service], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    private func prune() {
        let before = screens.count
        screens = screens.filter { Date.now.timeIntervalSince($0.value.lastSeen) < Self.staleAfter }
        if screens.count != before { onUpdate?() }
    }

    private func proofCharacteristic(of peripheral: CBPeripheral) -> CBCharacteristic? {
        peripheral.services?.first { $0.uuid == PassbyLinkUUID.service }?.characteristics?.first { $0.uuid == PassbyLinkUUID.proof }
    }

    private func writeNonce(to peripheral: CBPeripheral, characteristic: CBCharacteristic) {
        guard let nonce = nonces[peripheral.identifier] else { return }
        peripheral.writeValue(nonce, for: characteristic, type: .withResponse)
    }

    private func finishProof(_ id: UUID, with result: Result<LinkProof, Error>) {
        guard let waiter = proofWaiters.removeValue(forKey: id) else { return }
        nonces[id] = nil
        waiter.resume(with: result)
        disconnectIfIdle(id)
    }

    private func disconnectIfIdle(_ id: UUID) {
        guard !infoPending.contains(id), proofWaiters[id] == nil, let peripheral = peripherals[id] else { return }
        central?.cancelPeripheralConnection(peripheral)
    }

    // MARK: Olaylar (ana kuyrukta)

    private func handleState(_ state: CBManagerState) {
        switch state {
        case .poweredOn: scan()
        case .poweredOff: self.state = .poweredOff
        case .unauthorized: self.state = .unauthorized
        case .unsupported: self.state = .unsupported
        default: self.state = .idle
        }
        if state != .poweredOn {
            screens.removeAll()
            onUpdate?()
        }
    }

    private func handleDiscovery(_ peripheral: CBPeripheral, localName: String?, rssi: Double) {
        guard rssi < 0 else { return } // 127 = ölçülemedi
        let id = peripheral.identifier
        peripherals[id] = peripheral
        var screen = screens[id] ?? LinkedScreen(id: id, rssi: rssi, lastSeen: .now)
        screen.rssi = screens[id] == nil ? rssi : screen.rssi * 0.7 + rssi * 0.3
        screen.lastSeen = .now
        if screen.storeId == nil { screen.storeId = Self.storeId(fromLocalName: localName) }
        screens[id] = screen
        // Bilgiyi (mağaza + sunucu adresi) bir kez, yeterince yakındayken oku.
        if screen.url == nil, rssi > -85, !infoPending.contains(id) {
            infoPending.insert(id)
            peripheral.delegate = self
            central?.connect(peripheral)
        }
        onUpdate?()
    }

    private func handleInfo(_ id: UUID, data: Data?) {
        infoPending.remove(id)
        if let data,
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let store = json["store"] as? String, Catalog.shared.store(store) != nil {
            screens[id]?.storeId = store
            screens[id]?.name = json["name"] as? String
            screens[id]?.url = json["url"] as? String
            onUpdate?()
        }
        disconnectIfIdle(id)
    }
}

// MARK: - CoreBluetooth (geri çağrılar ana kuyrukta gelir)

extension LinkScanner: CBCentralManagerDelegate, CBPeripheralDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        MainActor.assumeIsolated { handleState(state) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let rssi = RSSI.doubleValue
        MainActor.assumeIsolated { handleDiscovery(peripheral, localName: name, rssi: rssi) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            peripheral.delegate = self
            peripheral.discoverServices([PassbyLinkUUID.service])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier
        MainActor.assumeIsolated {
            infoPending.remove(id)
            finishProof(id, with: .failure(LinkError.failed))
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier
        MainActor.assumeIsolated {
            infoPending.remove(id)
            if error == nil, proofWaiters[id] != nil {
                central.connect(peripheral)
            } else {
                finishProof(id, with: .failure(LinkError.failed))
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            guard let service = peripheral.services?.first(where: { $0.uuid == PassbyLinkUUID.service }) else {
                central?.cancelPeripheralConnection(peripheral)
                return
            }
            peripheral.discoverCharacteristics([PassbyLinkUUID.info, PassbyLinkUUID.proof], for: service)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            let id = peripheral.identifier
            if infoPending.contains(id), let info = service.characteristics?.first(where: { $0.uuid == PassbyLinkUUID.info }) {
                peripheral.readValue(for: info)
            }
            if proofWaiters[id] != nil, let proof = proofCharacteristic(of: peripheral) {
                writeNonce(to: peripheral, characteristic: proof)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            if error != nil {
                finishProof(peripheral.identifier, with: .failure(LinkError.failed))
            } else {
                peripheral.readValue(for: characteristic)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let value = characteristic.value
        let uuid = characteristic.uuid
        MainActor.assumeIsolated {
            let id = peripheral.identifier
            if uuid == PassbyLinkUUID.info {
                handleInfo(id, data: error == nil ? value : nil)
            } else if uuid == PassbyLinkUUID.proof {
                guard error == nil, let value, let proof = String(data: value, encoding: .utf8),
                      proof.count == 64, let nonce = nonces[id] else {
                    finishProof(id, with: .failure(LinkError.failed))
                    return
                }
                let hex = nonce.map { String(format: "%02x", $0) }.joined()
                finishProof(id, with: .success(LinkProof(nonce: hex, proof: proof)))
            }
        }
    }
}
