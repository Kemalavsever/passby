import SwiftUI

struct OnboardingView: View {
    var onFinish: () -> Void
    @State private var page = 0

    private struct Page {
        let title: LocalizedStringKey
        let message: LocalizedStringKey
        let scene: AnyView
    }

    private let pages: [Page] = [
        Page(title: "Vitrin seni tanısın",
             message: "Passby'li mağazaların önünden geçerken vitrin ekranı seni fark eder. Dokun, ekran senin olsun: sana özel ürünler, sanal deneme, indirim çarkı.",
             scene: AnyView(LiveWindowScene())),
        Page(title: "Teklifler seni bulsun",
             message: "Vitrinde baktığın ve denediğin ürünlerin indirimleri telefonuna, istersen bilgisayarına da gelir.",
             scene: AnyView(CrossDeviceScene())),
        Page(title: "Kontrol her zaman sende",
             message: "Ne paylaşacağına, teklifleri nerede ve ne sıklıkla göreceğine sen karar verirsin. Her izin kaydı cihazında saklanır.",
             scene: AnyView(ControlScene())),
    ]

    private var isLast: Bool { page == pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                PassbyWordmark(size: 20)
                Spacer()
                if !isLast {
                    Button("Geç", action: onFinish)
                        .font(.system(.subheadline, weight: .bold))
                        .foregroundStyle(Palette.inkSoft)
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 24)

            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { index in
                    pageView(pages[index], index: index).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            VStack(spacing: 22) {
                PageDots(count: pages.count, index: page)
                Button {
                    if isLast {
                        onFinish()
                    } else {
                        withAnimation(.snappy) { page += 1 }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(isLast ? "Hadi başlayalım" : "Devam")
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(.pb(isLast ? .signature : .primary))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .pbScreenBackground()
        .sensoryFeedback(.selection, trigger: page)
    }

    private func pageView(_ page: Page, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            page.scene
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 4)
                .padding(.bottom, 12)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: String(format: "%02d / %02d", index + 1, pages.count))
                    .font(.pbNumber(13, weight: .bold))
                    .foregroundStyle(Palette.primaryDeep)
                    .padding(.bottom, 10)
                Text(page.title)
                    .font(.pbDisplay(28))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
                Text(page.message)
                    .font(.pbCallout)
                    .foregroundStyle(Palette.inkSoft)
                    .lineSpacing(3)
                    .lineLimit(4)
                    .padding(.top, 12)
            }
            .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
        }
        .padding(.horizontal, 24)
        .padding(.top, 4)
    }
}

#Preview {
    OnboardingView {}
}
