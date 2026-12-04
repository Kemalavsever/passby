import SwiftUI

// Passby logosu: "P" gövdesi + göbek yayı + sağa yayılan iki sinyal dalgası.
// Geometri 100x100 birimlik karede tanımlıdır; ios/scripts/render_icon.swift ile birebir aynıdır.

private func markPoint(_ rect: CGRect, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
    let s = min(rect.width, rect.height) / 100
    return CGPoint(x: rect.midX + (x - 50) * s, y: rect.midY + (y - 50) * s)
}

/// "P" harfi (gövde + göbek).
struct PassbyLetterShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 100
        var path = Path()
        path.move(to: markPoint(rect, 24, 74))
        path.addLine(to: markPoint(rect, 24, 26))
        path.addLine(to: markPoint(rect, 34, 26))
        path.addArc(center: markPoint(rect, 34, 45), radius: 19 * s, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: markPoint(rect, 24, 64))
        return path
    }
}

/// Göbekle aynı merkezli sinyal dalgası.
struct PassbyWaveShape: Shape {
    var radius: CGFloat
    var spread: Double

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 100
        var path = Path()
        path.addArc(center: markPoint(rect, 34, 45), radius: radius * s, startAngle: .degrees(-spread), endAngle: .degrees(spread), clockwise: false)
        return path
    }
}

struct PassbyMark: View {
    var size: CGFloat = 64
    /// Karo zemini olsun mu (uygulama ikonu gibi)?
    var tiled = true
    var animated = false

    @State private var letter: CGFloat = 1
    @State private var firstWave = true
    @State private var secondWave = true

    private var letterColor: Color { tiled ? .white : Palette.ink }

    var body: some View {
        let inner = tiled ? size * 0.76 : size
        let unit = inner / 100
        ZStack {
            if tiled {
                RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                    .fill(Palette.night)
            }
            ZStack {
                PassbyLetterShape()
                    .trim(from: 0, to: letter)
                    .stroke(letterColor, style: StrokeStyle(lineWidth: 12 * unit, lineCap: .round, lineJoin: .round))
                PassbyWaveShape(radius: 33, spread: 38)
                    .stroke(Palette.primary, style: StrokeStyle(lineWidth: 8 * unit, lineCap: .round))
                    .opacity(firstWave ? 1 : 0)
                    .scaleEffect(firstWave ? 1 : 0.7, anchor: UnitPoint(x: 0.34, y: 0.45))
                PassbyWaveShape(radius: 45, spread: 32)
                    .stroke(Palette.primary.opacity(0.55), style: StrokeStyle(lineWidth: 8 * unit, lineCap: .round))
                    .opacity(secondWave ? 1 : 0)
                    .scaleEffect(secondWave ? 1 : 0.7, anchor: UnitPoint(x: 0.34, y: 0.45))
            }
            .frame(width: inner, height: inner)
        }
        .frame(width: size, height: size)
        .accessibilityLabel(Text(verbatim: "Passby"))
        .onAppear {
            guard animated else { return }
            letter = 0
            firstWave = false
            secondWave = false
            withAnimation(.easeInOut(duration: 0.7)) { letter = 1 }
            withAnimation(.spring(duration: 0.5, bounce: 0.4).delay(0.55)) { firstWave = true }
            withAnimation(.spring(duration: 0.5, bounce: 0.4).delay(0.75)) { secondWave = true }
        }
    }
}

/// Yazı logosu: "passby" — "by" Passby kırmızısı.
struct PassbyWordmark: View {
    var size: CGFloat = 28

    var body: some View {
        (Text(verbatim: "pass").foregroundStyle(Palette.ink) + Text(verbatim: "by").foregroundStyle(Palette.primary))
            .font(.system(size: size, weight: .black).width(.expanded))
            .tracking(-0.5)
            .accessibilityLabel(Text(verbatim: "Passby"))
    }
}

#Preview {
    VStack(spacing: 24) {
        PassbyMark(size: 120, animated: true)
        PassbyMark(size: 60, tiled: false)
        PassbyWordmark(size: 36)
    }
    .padding()
    .background(Palette.canvas)
}
