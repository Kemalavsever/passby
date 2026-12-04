import SwiftUI
import Vision
import VisionKit

/// "QR ile bağlan": vitrin ekranının köşesindeki QR kodu okutur ya da ekranda yazan kodu elle girdirir.
/// Bluetooth kapalıyken ya da izin verilmediğinde evrensel yedek yol budur.
struct QRConnectSheet: View {
    var onLink: (PassbyLink) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(PermissionsManager.self) private var permissions
    @State private var code = ""
    @State private var invalid = false
    @State private var handled = false

    private var scannerSupported: Bool { DataScannerViewController.isSupported }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    camera
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Ya da kodu yaz", subtitle: "Vitrin ekranında QR'ın altında yazar.")
                        HStack(spacing: 10) {
                            PBTextField(title: "Vitrin kodu", systemImage: "number", text: $code,
                                        capitalization: .characters, submitLabel: .go, onSubmit: submitCode)
                            Button("Bağlan", action: submitCode)
                                .buttonStyle(.pb(.primary, compact: true))
                                .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        if invalid {
                            Label("Bu kodla eşleşen bir vitrin yok.", systemImage: "exclamationmark.circle.fill")
                                .font(.pbFootnote)
                                .foregroundStyle(Palette.berry)
                        }
                    }
                }
                .padding(20)
            }
            .pbScreenBackground()
            .navigationTitle(Text("QR ile bağlan"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kapat") { dismiss() }
                        .foregroundStyle(Palette.ink)
                }
            }
            .task {
                if scannerSupported, permissions.camera == .notDetermined {
                    await permissions.requestCamera()
                }
            }
        }
    }

    @ViewBuilder private var camera: some View {
        if scannerSupported, permissions.camera == .granted {
            QRScannerView(onCode: handle)
                .frame(height: 340)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Palette.primary, lineWidth: 3)
                )
                .overlay(alignment: .bottom) {
                    Text("Vitrin ekranındaki QR'ı çerçeveye al")
                        .font(.system(.footnote, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Palette.ink.opacity(0.7)))
                        .padding(14)
                }
        } else {
            HStack(alignment: .top, spacing: 14) {
                IconTile(systemName: "camera.fill", size: 44)
                VStack(alignment: .leading, spacing: 6) {
                    Text(cameraTitle)
                        .font(.pbHeadline)
                        .foregroundStyle(Palette.ink)
                    Text("Vitrin ekranındaki kodu aşağıya yazarak da bağlanabilirsin.")
                        .font(.pbFootnote)
                        .foregroundStyle(Palette.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    if permissions.camera == .denied || permissions.camera == .restricted {
                        Button("Ayarlarda aç") { permissions.openSettings() }
                            .buttonStyle(.pb(.outline, compact: true))
                            .padding(.top, 4)
                    }
                }
            }
            .pbCard()
        }
    }

    private var cameraTitle: LocalizedStringKey {
        switch permissions.camera {
        case .denied, .restricted: "Kamera izni kapalı"
        case .notDetermined: "Kamera izni bekleniyor"
        default: "Bu cihazda QR okuyucu yok"
        }
    }

    private func submitCode() {
        handle(code)
    }

    private func handle(_ text: String) {
        guard !handled else { return }
        guard let link = PassbyLink.parse(code: text) else {
            invalid = true
            return
        }
        handled = true
        dismiss()
        onLink(link)
    }
}

/// VisionKit tabanlı canlı QR okuyucu.
private struct QRScannerView: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onCode = onCode
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onCode: (String) -> Void

        init(onCode: @escaping (String) -> Void) {
            self.onCode = onCode
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let value = barcode.payloadStringValue {
                    onCode(value)
                    return
                }
            }
        }
    }
}
