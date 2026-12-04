import CoreBluetooth
import CryptoKit
import Foundation
import Observation

/// Passby Link kimlikleri — ios/Passby/Services/LinkScanner.swift ile aynı olmalı (bkz. shared/protocol.md).
enum PassbyLinkUUID {
    static let service = CBUUID(string: "66256FFD-679A-4727-B795-62FE8D73419D")
    /// Okuma: {"v":1,"store":"kavak","name":"Kavak Denim","url":"http://192.168.1.20:8787"}
    static let info = CBUUID(string: "FCBFE2AF-D9CA-41F2-8CEE-C9AAE9998888")
    /// Yazma: 16 baytlık nonce. Okuma: HMAC-SHA256 imzası (64 karakter hex).
    static let proof = CBUUID(string: "D63E1EBE-C4F6-4FB4-8D84-CAC8CF96D541")
}

enum LinkCrypto {
    static let version = "passby-link/v1"

    static func proof(secretHex: String, storeId: String, nonceHex: String) -> String? {
        guard let key = Data(hex: secretHex) else { return nil }
        let message = Data("\(version)|\(storeId)|\(nonceHex)".utf8)
        let mac = HMAC<SHA256>.authenticationCode(for: message, using: SymmetricKey(data: key))
        return Data(mac).hexString
    }

    /// shared/link-test-vector.json ile Node sunucusunun ürettiği imzanın aynı olduğunu doğrular.
    static func selfTest(vectorPath: String) -> Bool {
        guard let data = FileManager.default.contents(atPath: vectorPath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let secret = json["secret"], let store = json["storeId"], let nonce = json["nonce"], let expected = json["proof"]
        else { return false }
        return proof(secretHex: secret, storeId: store, nonceHex: nonce) == expected
    }
}

/// Bu Mac'i bir Passby vitrini gibi Bluetooth ile yayınlar (Android TV uygulamasının yapacağı işin aynısı).
/// Telefon yaklaşınca bağlanır, bilgi karakteristiğini okur, nonce yazar ve imzayı okur.
@Observable
final class LinkBeacon: NSObject, CBPeripheralManagerDelegate {
    enum State: Equatable {
        case idle, unauthorized, poweredOff, unsupported, advertising
        case failed(String)
    }

    private(set) var state: State = .idle {
        didSet { if state != oldValue { report() } }
    }
    private(set) var handshakes = 0
    private(set) var lastHandshake: Date?
    private(set) var lastInfoRead: Date?

    @ObservationIgnored private var manager: CBPeripheralManager?
    @ObservationIgnored private var serviceAdded = false
    @ObservationIgnored private var nonces: [UUID: String] = [:]
    @ObservationIgnored private var storeId = ""
    @ObservationIgnored private var storeName = ""
    @ObservationIgnored private var url = ""
    @ObservationIgnored private var secret = ""

    var localName: String { "PB \(storeId.uppercased())" }

    func configure(storeId: String, storeName: String, url: String, secret: String) {
        let changed = storeId != self.storeId
        self.storeId = storeId
        self.storeName = storeName
        self.url = url
        self.secret = secret
        nonces.removeAll()
        if changed, state == .advertising { advertise() }
    }

    func start() {
        report()
        guard manager == nil else { return }
        // Ana kuyruk: tüm geri çağrılar arayüzle aynı iş parçacığında gelir.
        manager = CBPeripheralManager(delegate: self, queue: .main)
    }

    /// Durumu yerel vitrin sunucusuna bildirir (sunucu günlüğü, /api/health ve ekrandaki durum için).
    func report() {
        var request = URLRequest(url: URL(string: "http://localhost:8787/api/beacon")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let label: String = switch state {
        case .advertising: "advertising"
        case .unauthorized: "unauthorized"
        case .poweredOff: "poweredOff"
        case .unsupported: "unsupported"
        case .failed(let message): "failed: \(message)"
        case .idle: "waiting"
        }
        let body: [String: Any] = ["state": label, "name": localName, "store": storeId, "handshakes": handshakes]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        URLSession.shared.dataTask(with: request).resume()
    }

    // MARK: Yayın

    private func addService() {
        guard let manager, !serviceAdded else { return advertise() }
        let info = CBMutableCharacteristic(type: PassbyLinkUUID.info, properties: [.read], value: nil, permissions: [.readable])
        let proof = CBMutableCharacteristic(type: PassbyLinkUUID.proof, properties: [.read, .write], value: nil, permissions: [.readable, .writeable])
        let service = CBMutableService(type: PassbyLinkUUID.service, primary: true)
        service.characteristics = [info, proof]
        manager.add(service)
    }

    private func advertise() {
        guard let manager, manager.state == .poweredOn else { return }
        manager.stopAdvertising()
        manager.startAdvertising([
            CBAdvertisementDataLocalNameKey: localName,
            CBAdvertisementDataServiceUUIDsKey: [PassbyLinkUUID.service],
        ])
    }

    private var infoData: Data {
        let object: [String: Any] = ["v": 1, "store": storeId, "name": storeName, "url": url]
        return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }

    // MARK: CBPeripheralManagerDelegate

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        switch peripheral.state {
        case .poweredOn: addService()
        case .poweredOff: state = .poweredOff
        case .unauthorized: state = .unauthorized
        case .unsupported: state = .unsupported
        default: state = .idle
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error {
            state = .failed(error.localizedDescription)
            return
        }
        serviceAdded = true
        advertise()
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        state = error.map { .failed($0.localizedDescription) } ?? .advertising
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        let data: Data
        if request.characteristic.uuid == PassbyLinkUUID.info {
            data = infoData
            lastInfoRead = .now
        } else if request.characteristic.uuid == PassbyLinkUUID.proof,
                  let nonce = nonces[request.central.identifier],
                  let proof = LinkCrypto.proof(secretHex: secret, storeId: storeId, nonceHex: nonce) {
            data = Data(proof.utf8)
            if request.offset == 0 {
                handshakes += 1
                lastHandshake = .now
                report()
            }
        } else {
            peripheral.respond(to: request, withResult: .readNotPermitted)
            return
        }
        guard request.offset <= data.count else {
            peripheral.respond(to: request, withResult: .invalidOffset)
            return
        }
        request.value = data.subdata(in: request.offset..<data.count)
        peripheral.respond(to: request, withResult: .success)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        guard let first = requests.first else { return }
        for request in requests {
            guard request.characteristic.uuid == PassbyLinkUUID.proof, let value = request.value, value.count == 16 else {
                peripheral.respond(to: first, withResult: .invalidAttributeValueLength)
                return
            }
            nonces[request.central.identifier] = value.hexString
        }
        peripheral.respond(to: first, withResult: .success)
    }
}

extension Data {
    init?(hex: String) {
        guard hex.count.isMultiple(of: 2) else { return nil }
        var bytes: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bytes)
    }

    var hexString: String { map { String(format: "%02x", $0) }.joined() }
}
