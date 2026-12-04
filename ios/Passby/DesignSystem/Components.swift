import SwiftUI

// MARK: - Kart

struct CardModifier: ViewModifier {
    var padding: CGFloat
    var radius: CGFloat
    var fill: Color

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Palette.line, lineWidth: 1))
            .shadow(color: Palette.shadow, radius: 12, x: 0, y: 4)
    }
}

extension View {
    func pbCard(padding: CGFloat = 18, radius: CGFloat = 22, fill: Color = Palette.surface) -> some View {
        modifier(CardModifier(padding: padding, radius: radius, fill: fill))
    }

    /// Ekran zemini: nötr açık gri tuval.
    func pbScreenBackground() -> some View {
        background(Palette.canvas.ignoresSafeArea())
    }
}

// MARK: - Başlıklar

struct ScreenHeader<Trailing: View>: View {
    let overline: LocalizedStringKey?
    let title: LocalizedStringKey
    @ViewBuilder var trailing: Trailing

    init(overline: LocalizedStringKey? = nil, title: LocalizedStringKey, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.overline = overline
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                if let overline {
                    Text(overline)
                        .font(.pbOverline)
                        .tracking(1.2)
                        .textCase(.uppercase)
                        .foregroundStyle(Palette.primaryDeep)
                }
                Text(title)
                    .font(.pbTitle)
                    .foregroundStyle(Palette.ink)
            }
            Spacer(minLength: 12)
            trailing
        }
    }
}

struct SectionHeader: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.pbTitle3)
                .foregroundStyle(Palette.ink)
            if let subtitle {
                Text(subtitle)
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - İkon karosu

struct IconTile: View {
    let systemName: String
    var tint: Color = Palette.primary
    var background: Color = Palette.primarySoft
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).fill(background))
    }
}

// MARK: - Çip

struct Chip: View {
    let label: Text
    var swatch: Color?
    var systemImage: String?
    var isSelected: Bool
    var action: () -> Void

    init(_ title: LocalizedStringKey, systemImage: String? = nil, isSelected: Bool, action: @escaping () -> Void) {
        label = Text(title)
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.action = action
    }

    init(verbatim title: String, swatch: Color? = nil, isSelected: Bool, action: @escaping () -> Void) {
        label = Text(verbatim: title)
        self.swatch = swatch
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let swatch {
                    Circle()
                        .fill(swatch)
                        .overlay(Circle().strokeBorder(Palette.ink.opacity(0.12), lineWidth: 1))
                        .frame(width: 14, height: 14)
                }
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 13, weight: .semibold))
                }
                label.font(.system(.subheadline, weight: .semibold))
                if isSelected {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy))
                }
            }
            .foregroundStyle(isSelected ? .white : Palette.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 38)
            .background(Capsule().fill(isSelected ? Palette.primary : Palette.surface))
            .overlay(Capsule().strokeBorder(isSelected ? .clear : Palette.line, lineWidth: 1.2))
        }
        .buttonStyle(PressScaleStyle())
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

/// Salt okunur küçük etiket.
struct Tag: View {
    let text: Text
    var tint: Color = Palette.primaryDeep
    var fill: Color = Palette.primarySoft
    var systemImage: String?

    init(_ title: LocalizedStringKey, systemImage: String? = nil, tint: Color = Palette.primaryDeep, fill: Color = Palette.primarySoft) {
        text = Text(title)
        self.systemImage = systemImage
        self.tint = tint
        self.fill = fill
    }

    init(verbatim title: String, systemImage: String? = nil, tint: Color = Palette.primaryDeep, fill: Color = Palette.primarySoft) {
        text = Text(verbatim: title)
        self.systemImage = systemImage
        self.tint = tint
        self.fill = fill
    }

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 10, weight: .bold)) }
            text.font(.pbCaption)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(fill))
    }
}

// MARK: - Akış düzeni (etiket bulutu)

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

// MARK: - Durum hapı

struct PulsingDot: View {
    var color: Color
    var size: CGFloat = 8
    var isPulsing = true
    @State private var animate = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .background {
                if isPulsing {
                    Circle()
                        .fill(color.opacity(0.35))
                        .scaleEffect(animate ? 2.6 : 1)
                        .opacity(animate ? 0 : 1)
                }
            }
            .onAppear {
                guard isPulsing else { return }
                withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { animate = true }
            }
    }
}

struct StatusPill: View {
    let text: Text
    var color: Color
    var isPulsing = false
    var fill: Color = Palette.surface

    var body: some View {
        HStack(spacing: 8) {
            PulsingDot(color: color, size: 7, isPulsing: isPulsing)
            text
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(fill))
        .overlay(Capsule().strokeBorder(Palette.line, lineWidth: 1))
    }
}

// MARK: - Sayfa göstergesi

struct PageDots: View {
    let count: Int
    let index: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == index ? Palette.primary : Palette.line)
                    .frame(width: i == index ? 26 : 8, height: 8)
            }
        }
        .animation(.spring(duration: 0.35), value: index)
    }
}

// MARK: - İlerleme halkası

struct ProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 7
    var tint: Color = Palette.primary

    var body: some View {
        ZStack {
            Circle().stroke(Palette.line, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.spring(duration: 0.6), value: progress)
    }
}

// MARK: - Bilet şekli (kuponlar)

/// Üst ve alt kenarında yarım daire çentikleri olan bilet.
struct TicketShape: Shape {
    /// Çentiğin soldan uzaklığı.
    var notchX: CGFloat
    var notchRadius: CGFloat = 10
    var cornerRadius: CGFloat = 20

    func path(in rect: CGRect) -> Path {
        let r = cornerRadius
        let n = notchRadius
        let nx = rect.minX + notchX
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        p.addLine(to: CGPoint(x: nx - n, y: rect.minY))
        p.addArc(center: CGPoint(x: nx, y: rect.minY), radius: n, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: nx + n, y: rect.maxY))
        p.addArc(center: CGPoint(x: nx, y: rect.maxY), radius: n, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// Dikey kesik çizgi (bilet delikleri).
struct DashedLine: Shape {
    var vertical = true

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if vertical {
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
        return p
    }
}

// MARK: - Mağaza monogramı

struct StoreBadge: View {
    let store: Store
    var size: CGFloat = 44

    var body: some View {
        Text(verbatim: store.monogram)
            .font(.system(size: size * 0.42, weight: .black).width(.expanded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(store.accentColor))
    }
}

// MARK: - Boş durum

struct EmptyState: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        VStack(spacing: 10) {
            IconTile(systemName: systemImage, tint: Palette.inkSoft, background: Palette.sunk, size: 56)
            Text(title)
                .font(.pbHeadline)
                .foregroundStyle(Palette.ink)
            Text(message)
                .font(.pbFootnote)
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
    }
}
