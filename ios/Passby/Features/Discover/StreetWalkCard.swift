import SwiftUI

/// Demo yürüyüşü: caddedeki vitrinler ve kullanıcının konumu (sunum ve simülatör için).
struct StreetWalkCard: View {
    @Environment(ProximityEngine.self) private var proximity

    var body: some View {
        let catalog = Catalog.shared
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconTile(systemName: "figure.walk", tint: Palette.primary, background: Palette.primarySoft, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Demo yürüyüşü")
                        .font(.pbHeadline)
                        .foregroundStyle(Palette.ink)
                    Text(verbatim: catalog.street.name.text)
                        .font(.pbFootnote)
                        .foregroundStyle(Palette.inkSoft)
                }
                Spacer()
                IconButton(systemName: proximity.isWalking ? "pause.fill" : "play.fill",
                           tint: .white, fill: Palette.primary, size: 40) {
                    proximity.toggleWalking()
                }
                .accessibilityLabel(Text(proximity.isWalking ? "Durdur" : "Yürü"))
                IconButton(systemName: "forward.end.fill", size: 40) {
                    proximity.skipToNextStore()
                }
                .accessibilityLabel(Text("Sonraki vitrine geç"))
            }

            GeometryReader { geo in
                let width = geo.size.width
                let length = catalog.street.length
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.sunk).frame(height: 10)
                    Capsule()
                        .fill(Palette.primarySoft)
                        .frame(width: max(10, width * proximity.walkerX / length), height: 10)
                    ForEach(catalog.stores) { store in
                        let x = width * store.streetX / length
                        Text(verbatim: store.monogram)
                            .font(.system(size: 9, weight: .black).width(.expanded))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(proximity.nearbyStoreId == store.id ? Palette.primary : store.accentColor))
                            .position(x: x, y: store.side == .left ? 2 : 34)
                    }
                    Image(systemName: "figure.walk")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .scaleEffect(x: proximity.direction > 0 ? 1 : -1)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Palette.ink))
                        .position(x: width * proximity.walkerX / length, y: 18)
                }
                .frame(height: 36)
                .offset(y: 0)
            }
            .frame(height: 36)
            .padding(.horizontal, 10)
            .animation(.linear(duration: 0.1), value: proximity.walkerX)

            Text(proximity.isDwelling
                 ? "Vitrinin önünde duruyorsun — Keşfet'teki kartla bağlan."
                 : "Gerçek vitrin donanımı olmadan caddede yürüyormuş gibi simüle edilir.")
                .font(.pbFootnote)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .pbCard()
    }
}
