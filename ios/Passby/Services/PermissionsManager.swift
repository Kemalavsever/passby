import AVFoundation
import CoreBluetooth
import Network
import Observation
import UIKit
import UserNotifications

enum PermissionState: String {
    case notDetermined, granted, denied, restricted, unsupported, off
}

/// Bluetooth, bildirim, kamera ve yerel ağ izinlerinin GERÇEK sistem durumunu izler.
/// (v2'de konum izni kaldırıldı: yakınlık artık vitrinin kendi Bluetooth yayınından ölçülür.)
@Observable
final class PermissionsManager: NSObject {
    private(set) var bluetooth: PermissionState = .notDetermined
    private(set) var notifications: PermissionState = .notDetermined
    private(set) var camera: PermissionState = .notDetermined
    private(set) var localNetwork: PermissionState = .notDetermined

    /// Bir izin değiştiğinde çağrılır — izin geçmişine yazmak için.
    @ObservationIgnored var onChange: ((ConsentKind, PermissionState) -> Void)?

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var browser: NWBrowser?
    private static let localNetworkKey = "pb.permission.localNetwork"

    override init() {
        super.init()
        if let raw = UserDefaults.standard.string(forKey: Self.localNetworkKey),
           let stored = PermissionState(rawValue: raw) {
            localNetwork = stored
        }
        refresh()
    }

    /// Kullanıcıya gösterilen izinlerden kaç tanesi açık (bkz. `DevicePermission`).
    var grantedCount: Int {
        [bluetooth, notifications, camera].filter { $0 == .granted }.count
    }

    func refresh() {
        // İzin önceden verildiyse merkezi yöneticiyi (uyarı göstermeden) oluşturup açık/kapalı durumunu öğren.
        if CBManager.authorization == .allowedAlways, central == nil {
            central = CBCentralManager(delegate: self, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        }
        updateBluetooth(state: central?.state)
        updateCamera()
        Task { await refreshNotifications() }
    }

    // MARK: İstekler

    func requestBluetooth() {
        switch CBManager.authorization {
        case .notDetermined:
            central = CBCentralManager(delegate: self, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        case .denied, .restricted:
            openSettings()
        default:
            refresh()
        }
    }

    /// Kamera yalnızca vitrin ekranındaki QR kodu okumak için kullanılır.
    func requestCamera() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined:
            _ = await AVCaptureDevice.requestAccess(for: .video)
        case .denied, .restricted:
            openSettings()
        default:
            break
        }
        updateCamera()
    }

    func requestNotifications() async {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined:
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        case .denied:
            openSettings()
        default:
            break
        }
        await refreshNotifications()
    }

    /// Yerel ağ izninin sorgulama API'si yoktur; Bonjour taraması başlatınca iOS izni kendisi sorar.
    func requestLocalNetwork() {
        if localNetwork == .denied {
            openSettings()
            return
        }
        browser?.cancel()
        let browser = NWBrowser(for: .bonjour(type: "_passby._tcp", domain: nil), using: .tcp)
        browser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in self?.handleBrowser(state) }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: Durum güncelleme

    private func handleBrowser(_ state: NWBrowser.State) {
        switch state {
        case .ready:
            setLocalNetwork(.granted)
        case .waiting(let error), .failed(let error):
            if case .dns(let code) = error, code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) {
                setLocalNetwork(.denied)
            }
        default:
            break
        }
    }

    private func setLocalNetwork(_ state: PermissionState) {
        UserDefaults.standard.set(state.rawValue, forKey: Self.localNetworkKey)
        if localNetwork != state {
            localNetwork = state
            onChange?(.localNetwork, state)
        }
    }

    private func updateBluetooth(state: CBManagerState?) {
        let value: PermissionState
        switch CBManager.authorization {
        case .notDetermined: value = .notDetermined
        case .denied: value = .denied
        case .restricted: value = .restricted
        case .allowedAlways:
            switch state {
            case .poweredOff: value = .off
            case .unsupported: value = .unsupported
            default: value = .granted
            }
        @unknown default: value = .notDetermined
        }
        if bluetooth != value {
            bluetooth = value
            onChange?(.bluetooth, value)
        }
    }

    private func updateCamera() {
        let value: PermissionState
        if AVCaptureDevice.default(for: .video) == nil {
            value = .unsupported
        } else {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .notDetermined: value = .notDetermined
            case .denied: value = .denied
            case .restricted: value = .restricted
            case .authorized: value = .granted
            @unknown default: value = .notDetermined
            }
        }
        if camera != value {
            camera = value
            onChange?(.camera, value)
        }
    }

    private func refreshNotifications() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let value: PermissionState = switch status {
        case .notDetermined: .notDetermined
        case .denied: .denied
        default: .granted
        }
        if notifications != value {
            notifications = value
            onChange?(.notifications, value)
        }
    }
}

extension PermissionsManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor in self.updateBluetooth(state: state) }
    }
}
