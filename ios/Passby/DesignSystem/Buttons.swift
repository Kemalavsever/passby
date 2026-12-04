import SwiftUI

/// Passby buton stilleri. Kullanım: `.buttonStyle(.pb(.primary))`
struct PBButtonStyle: ButtonStyle {
    enum Kind {
        /// Turuncu dolgu — ekrandaki ana eylem.
        case primary
        /// Açık turuncu dolgu — ikincil eylem.
        case secondary
        /// Siyah dolgu — açık zeminde kahraman eylem.
        case signature
        /// Volt dolgu + siyah yazı — koyu kartlardaki kahraman eylem ("Vitrini Ele Geçir").
        case volt
        /// Yarı saydam beyaz — koyu kartlardaki ikincil eylem.
        case ghost
        /// Beyaz zemin + çizgi — sakin eylem.
        case outline
        /// Kırmızımsı — yıkıcı eylem.
        case danger
    }

    var kind: Kind = .primary
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        PBButtonBody(configuration: configuration, kind: kind, compact: compact)
    }
}

extension ButtonStyle where Self == PBButtonStyle {
    static func pb(_ kind: PBButtonStyle.Kind = .primary, compact: Bool = false) -> PBButtonStyle {
        PBButtonStyle(kind: kind, compact: compact)
    }
}

private struct PBButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let kind: PBButtonStyle.Kind
    let compact: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(compact ? .system(.subheadline, weight: .bold) : .system(.headline, weight: .bold))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, compact ? 16 : 22)
            .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 40 : 56)
            .background(background)
            .overlay {
                if kind == .outline {
                    Capsule().strokeBorder(Palette.line, lineWidth: 1.5)
                }
            }
            .shadow(color: shadowColor, radius: 16, y: 8)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
            .contentShape(Capsule())
    }

    private var shadowColor: Color {
        switch kind {
        case .signature: Color.black.opacity(0.25)
        case .volt: Palette.volt.opacity(0.35)
        case .primary: Palette.primary.opacity(0.25)
        default: .clear
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary, .signature, .ghost: .white
        case .volt: Palette.night
        case .secondary: Palette.ink
        case .outline: Palette.ink
        case .danger: Palette.berry
        }
    }

    @ViewBuilder private var background: some View {
        let pressed = configuration.isPressed
        switch kind {
        case .primary:
            Capsule().fill(pressed ? Palette.primaryDeep : Palette.primary)
        case .secondary:
            Capsule().fill(Palette.sunk.opacity(pressed ? 0.7 : 1))
        case .signature:
            Capsule().fill(pressed ? Palette.nightRaised : Palette.night)
        case .volt:
            Capsule().fill(Palette.volt).brightness(pressed ? -0.08 : 0)
        case .ghost:
            Capsule().fill(Color.white.opacity(pressed ? 0.22 : 0.14))
        case .outline:
            Capsule().fill(pressed ? Palette.sunk : Palette.surface)
        case .danger:
            Capsule().fill(Palette.berrySoft.opacity(pressed ? 0.7 : 1))
        }
    }
}

/// Yuvarlak ikon butonu (kapat, geri, ayarlar vb.)
struct IconButton: View {
    let systemName: String
    var tint: Color = Palette.ink
    var fill: Color = Palette.surface
    var size: CGFloat = 40
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.4, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(Circle().fill(fill))
                .overlay(Circle().strokeBorder(Palette.line, lineWidth: fill == Palette.surface ? 1 : 0))
        }
        .buttonStyle(PressScaleStyle())
    }
}

/// Basınca hafifçe küçülen, görünümü değiştirmeyen stil (kartlar için).
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}
