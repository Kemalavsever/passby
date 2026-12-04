import SwiftUI

/// Vitrin hikâyesi: mağazanın güncel teklifleri tam ekran, otomatik ilerleyen kartlar halinde.
/// Sağa dokun → sonraki, sola dokun → önceki, basılı tut → duraklat. Görülen ürün bir ilgi sinyalidir.
struct StoryViewer: View {
    let store: Store
    @Bindable var account: Account

    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @State private var index = 0
    @State private var progress: Double = 0
    @State private var paused = false
    @State private var recorded: Set<String> = []

    private static let duration: Double = 5
    private var looks: [Look] { Catalog.shared.looks(for: store.id) }
    private var look: Look? { looks.indices.contains(index) ? looks[index] : nil }

    var body: some View {
        ZStack {
            background
            VStack(spacing: 0) {
                progressBars
                    .padding(.top, 8)
                header
                    .padding(.top, 12)
                Spacer(minLength: 12)
                if let look {
                    product(look)
                        .id(look.id)
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.94)), removal: .opacity))
                }
                Spacer(minLength: 12)
                if let look {
                    footer(look)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 12)
        }
        .overlay {
            // Dokunma bölgeleri (üst bar ve alt butonlar hariç orta alan).
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).onTapGesture { step(-1) }
                Color.clear.contentShape(Rectangle()).onTapGesture { step(1) }
            }
            .padding(.top, 90)
            .padding(.bottom, 170)
            .onLongPressGesture(minimumDuration: 0.25, perform: {}, onPressingChanged: { paused = $0 })
        }
        .statusBarHidden()
        .animation(.spring(duration: 0.4), value: index)
        .task(id: index) { await run() }
        .onAppear { record() }
        .onChange(of: index) { record() }
    }

    // MARK: Parçalar

    private var background: some View {
        ZStack {
            Palette.night
            RadialGradient(colors: [store.accentColor.opacity(0.9), store.accentColor.opacity(0.15), .clear],
                           center: .init(x: 0.5, y: 0.42), startRadius: 10, endRadius: 420)
        }
        .ignoresSafeArea()
    }

    private var progressBars: some View {
        HStack(spacing: 4) {
            ForEach(looks.indices, id: \.self) { i in
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.28))
                        Capsule().fill(.white)
                            .frame(width: geo.size.width * (i < index ? 1 : i == index ? progress : 0))
                    }
                }
                .frame(height: 3)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            StoryAvatar(store: store, seen: true, size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: store.name)
                    .font(.system(.subheadline, weight: .bold))
                Text("Sponsorlu · Vitrin hikâyesi")
                    .font(.caption)
                    .opacity(0.7)
            }
            .foregroundStyle(.white)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel(Text("Kapat"))
        }
    }

    private func product(_ look: Look) -> some View {
        ZStack {
            Circle()
                .fill(.white.opacity(0.1))
                .frame(width: 290, height: 290)
            Circle()
                .strokeBorder(.white.opacity(0.15), lineWidth: 1)
                .frame(width: 340, height: 340)
            LookArt(look: look)
                .frame(width: 230, height: 230)
                .shadow(color: .black.opacity(0.35), radius: 24, y: 14)
            Text(verbatim: store.percentText)
                .font(.pbDisplay(30))
                .foregroundStyle(Palette.night)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(Palette.volt))
                .rotationEffect(.degrees(-8))
                .offset(x: 110, y: -120)
        }
    }

    private func footer(_ look: Look) -> some View {
        let offer = Offer(look: look, score: 0, reasons: [])
        let catalog = Catalog.shared
        let saved = account.isSaved(look.id)
        return VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: store.offer.text.text.uppercased())
                .font(.pbOverline)
                .tracking(1.2)
                .foregroundStyle(Palette.volt)
            Text(verbatim: look.name.text)
                .font(.pbDisplay(32))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(verbatim: catalog.formattedPrice(offer.discountedPrice))
                    .font(.pbNumber(28))
                    .foregroundStyle(.white)
                Text(verbatim: catalog.formattedPrice(look.price))
                    .font(.system(size: 17, weight: .semibold))
                    .strikethrough()
                    .foregroundStyle(.white.opacity(0.5))
            }
            HStack(spacing: 10) {
                Button {
                    session.toggleSaved(look)
                } label: {
                    Label(saved ? "Kaydedildi" : "Kaydet", systemImage: saved ? "heart.fill" : "heart")
                }
                .buttonStyle(.pb(saved ? .volt : .ghost))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Akış

    private func run() async {
        progress = 0
        let tick = 1.0 / 30
        while progress < 1 {
            try? await Task.sleep(for: .seconds(tick))
            if Task.isCancelled { return }
            if !paused { progress = min(1, progress + tick / Self.duration) }
        }
        step(1)
    }

    private func step(_ delta: Int) {
        let next = index + delta
        if next >= looks.count {
            dismiss()
        } else if next < 0 {
            progress = 0
        } else {
            index = next
        }
    }

    /// Hikâyede görülen her ürün oturumda bir kez ilgi sinyali olarak kaydedilir.
    private func record() {
        guard let look, !recorded.contains(look.id) else { return }
        recorded.insert(look.id)
        session.recordActivity(.storyViewed, store: store.id, look: look.id)
    }
}
