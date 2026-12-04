import SwiftUI

/// Açılış: sistem açılış ekranındaki logodan kesintisiz devam eder, yaylar açılır, yazı logosu belirir.
struct SplashView: View {
    var onFinish: () -> Void
    @State private var showWordmark = false

    var body: some View {
        ZStack {
            Palette.canvas.ignoresSafeArea()
            PassbyMark(size: 96, animated: true)
            VStack(spacing: 8) {
                PassbyWordmark(size: 30)
                Text("Vitrinler seni tanısın.")
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
            }
            .opacity(showWordmark ? 1 : 0)
            .offset(y: showWordmark ? 100 : 110)
        }
        .task {
            withAnimation(.easeOut(duration: 0.5).delay(0.8)) { showWordmark = true }
            try? await Task.sleep(for: .seconds(1.9))
            onFinish()
        }
    }
}

#Preview {
    SplashView {}
}
