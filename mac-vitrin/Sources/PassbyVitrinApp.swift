import AppKit
import SwiftUI
import WebKit

// Passby Vitrin — bu Mac'i mağazadaki akıllı vitrin televizyonu gibi çalıştırır:
// vitrin ekranını tam ekran gösterir ve Bluetooth ile Passby yayını yapar.
// Derleme: mac-vitrin/build.sh

@main
struct PassbyVitrinApp: App {
    @State private var model = VitrinModel()

    init() {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--selftest"), args.indices.contains(index + 1) {
            let ok = LinkCrypto.selfTest(vectorPath: args[index + 1])
            print(ok ? "✓ imza test vektörüyle aynı" : "✕ imza test vektörüyle uyuşmuyor")
            exit(ok ? 0 : 1)
        }
    }

    var body: some Scene {
        WindowGroup("Passby Vitrin") {
            ContentView()
                .environment(model)
                .frame(minWidth: 960, minHeight: 600)
                .task { await model.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

private enum Theme {
    static let night = Color(red: 0.055, green: 0.055, blue: 0.07)
    static let volt = Color(red: 0.83, green: 1, blue: 0.25)
    static let red = Color(red: 1, green: 0.24, blue: 0.18)
}

struct ContentView: View {
    @Environment(VitrinModel.self) private var model
    @State private var showControls = true
    @State private var reloadToken = 0

    var body: some View {
        ZStack(alignment: .top) {
            Theme.night.ignoresSafeArea()
            if model.server == .online {
                DisplayWebView(url: model.displayURL, reloadToken: reloadToken)
                    .ignoresSafeArea()
            } else {
                StartupView()
            }
            if showControls {
                ControlBar(onHide: { showControls = false })
                    .padding(.top, 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: showControls)
        .onChange(of: model.takeoverCount) {
            // Telefon "Vitrini Ele Geçir" dedi: pencereyi öne getir, tam ekran TV moduna geç.
            NSApp.activate(ignoringOtherApps: true)
            if let window = NSApp.windows.first(where: { $0.isVisible }) ?? NSApp.windows.first {
                window.deminiaturize(nil)
                window.makeKeyAndOrderFront(nil)
                if !window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
            }
            showControls = false
        }
        .background {
            // ⌘K: kontrol çubuğunu göster/gizle (TV modunda gizli kalır).
            ZStack {
                Button("") { showControls.toggle() }
                    .keyboardShortcut("k", modifiers: .command)
                // ⌘R: vitrin ekranını önbelleksiz yenile
                Button("") { reloadToken += 1 }
                    .keyboardShortcut("r", modifiers: .command)
            }
            .opacity(0)
        }
    }
}

private struct StartupView: View {
    @Environment(VitrinModel.self) private var model

    var body: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large).tint(.white)
            Group {
                switch model.server {
                case .offline(let message): Text(message)
                case .starting: Text("Vitrin sunucusu başlatılıyor…")
                default: Text("Vitrin sunucusu aranıyor…")
                }
            }
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(.white.opacity(0.8))
            if case .offline = model.server {
                Button("Tekrar dene") { Task { await model.start() } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Üstte yüzen koyu kontrol çubuğu: mağaza seçimi, Bluetooth durumu, son el sıkışma, tam ekran.
private struct ControlBar: View {
    @Environment(VitrinModel.self) private var model
    var onHide: () -> Void

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 14) {
            HStack(spacing: 0) {
                Text(verbatim: "pass").foregroundStyle(.white)
                Text(verbatim: "by").foregroundStyle(Theme.red)
            }
            .font(.system(size: 17, weight: .black).width(.expanded))

            Picker(selection: $model.storeId) {
                ForEach(model.stores) { store in
                    Text(verbatim: store.name).tag(store.id)
                }
            } label: {
                EmptyView()
            }
            .labelsHidden()
            .frame(width: 170)

            pill(beaconText, color: beaconColor)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if let last = model.beacon.lastHandshake {
                    let seconds = Int(context.date.timeIntervalSince(last))
                    pill(String(localized: "Telefon el sıkıştı · \(seconds) sn önce · toplam \(model.beacon.handshakes)"), color: Theme.volt)
                } else if model.beacon.lastInfoRead != nil {
                    pill(String(localized: "Telefon vitrini buldu"), color: .white)
                }
            }
            if let build = Bundle.main.object(forInfoDictionaryKey: "PassbyBuildDate") as? String {
                Text(verbatim: "Sürüm \(build)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
            }
            if let lan = model.lanURL {
                Text(verbatim: lan)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 8)
            Button {
                NSApp.keyWindow?.toggleFullScreen(nil)
                onHide()
            } label: {
                Label("TV modu", systemImage: "arrow.up.left.and.arrow.down.right")
            }
            Button(action: onHide) {
                Image(systemName: "chevron.up")
            }
            .help(Text("Gizle (⌘K ile geri getir)"))
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Capsule().fill(Theme.night.opacity(0.92)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
        .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
        .padding(.horizontal, 20)
    }

    private var beaconText: String {
        switch model.beacon.state {
        case .advertising: String(localized: "Bluetooth yayında · \(model.beacon.localName)")
        case .unauthorized: String(localized: "Bluetooth izni gerekli (Sistem Ayarları → Gizlilik)")
        case .poweredOff: String(localized: "Bluetooth kapalı")
        case .unsupported: String(localized: "Bu Mac Bluetooth yayınını desteklemiyor")
        case .failed(let message): message
        case .idle: String(localized: "Bluetooth hazırlanıyor…")
        }
    }

    private var beaconColor: Color {
        switch model.beacon.state {
        case .advertising: Theme.volt
        case .idle: .white
        default: Theme.red
        }
    }

    private func pill(_ text: String, color: Color) -> some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(verbatim: text)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(.white.opacity(0.1)))
    }
}

/// Vitrin ekranı (display/public) — Android TV'deki WebView'in Mac karşılığı.
struct DisplayWebView: NSViewRepresentable {
    let url: URL
    /// Arttıkça sayfa önbelleksiz yeniden yüklenir (⌘R).
    var reloadToken = 0

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // Önbellek yok: vitrin sayfası her açılışta sunucudan taze yüklenir (eski sürüm görünmesin).
        configuration.websiteDataStore = .nonPersistent()
        // Canlı Ayna: kamera görüntüsü kullanıcı etkileşimi beklemeden oynatılabilsin.
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.uiDelegate = context.coordinator
        view.setValue(false, forKey: "drawsBackground")
        view.isInspectable = true // Safari → Geliştir menüsünden incelenebilir
        view.load(URLRequest(url: url))
        context.coordinator.loaded = url
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        guard context.coordinator.loaded != url || context.coordinator.reloadToken != reloadToken else { return }
        context.coordinator.loaded = url
        context.coordinator.reloadToken = reloadToken
        view.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData))
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKUIDelegate {
        var loaded: URL?
        var reloadToken = 0

        /// Vitrin sayfası (yalnızca yerel sunucu) Canlı Ayna için kamerayı ister; macOS kamera iznini ayrıca sorar.
        func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                     initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                     decisionHandler: @escaping (WKPermissionDecision) -> Void) {
            let local = ["localhost", "127.0.0.1"].contains(origin.host) && type == .camera
            decisionHandler(local ? .grant : .deny)
        }
    }
}
