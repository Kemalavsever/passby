import SwiftUI

/// Passby metin alanı: ikon + yuvarlatılmış kutu + odakta turuncu çerçeve.
struct PBTextField: View {
    let title: LocalizedStringKey
    let systemImage: String
    @Binding var text: String
    var isSecure = false
    var contentType: UITextContentType?
    var keyboard: UIKeyboardType = .default
    var capitalization: TextInputAutocapitalization = .never
    var submitLabel: SubmitLabel = .next
    var onSubmit: () -> Void = {}

    @State private var reveal = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(focused ? Palette.primary : Palette.inkSoft)
                .frame(width: 22)
            Group {
                if isSecure && !reveal {
                    SecureField(text: $text, prompt: Text(title).foregroundStyle(Palette.inkFaint)) { Text(title) }
                } else {
                    TextField(text: $text, prompt: Text(title).foregroundStyle(Palette.inkFaint)) { Text(title) }
                }
            }
            .focused($focused)
            .textContentType(contentType)
            .keyboardType(keyboard)
            .textInputAutocapitalization(capitalization)
            .autocorrectionDisabled()
            .submitLabel(submitLabel)
            .onSubmit(onSubmit)
            .font(.pbBody)
            .foregroundStyle(Palette.ink)
            if isSecure {
                Button {
                    reveal.toggle()
                } label: {
                    Image(systemName: reveal ? "eye.slash" : "eye")
                        .foregroundStyle(Palette.inkSoft)
                }
                .accessibilityLabel(Text(reveal ? "Şifreyi gizle" : "Şifreyi göster"))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.surface))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(focused ? Palette.primary : Palette.line, lineWidth: focused ? 2 : 1)
        )
        .animation(.easeOut(duration: 0.15), value: focused)
    }
}

/// Hap şeklinde bölümlü seçici; seçili dilim kayarak geçer.
struct SegmentedPills<Value: Hashable>: View {
    let options: [(value: Value, title: LocalizedStringKey)]
    @Binding var selection: Value
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let isSelected = option.value == selection
                Button {
                    withAnimation(.spring(duration: 0.35, bounce: 0.2)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.system(.subheadline, weight: .bold))
                        .foregroundStyle(isSelected ? Palette.ink : Palette.inkSoft)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(Palette.surface)
                                    .shadow(color: Palette.shadow, radius: 6, y: 2)
                                    .matchedGeometryEffect(id: "pill", in: namespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Palette.sunk))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Başlık + açıklama + anahtar satırı.
struct ToggleRow: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var tint: Color = Palette.primary
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            IconTile(systemName: systemImage, tint: tint, background: tint.opacity(0.14), size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.pbHeadline)
                    .foregroundStyle(Palette.ink)
                Text(message)
                    .font(.pbFootnote)
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle(isOn: $isOn) { Text(title) }
                .labelsHidden()
                .tint(tint)
        }
    }
}
