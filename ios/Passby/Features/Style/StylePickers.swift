import SwiftUI

// Tarz tercihleri için ortak seçiciler — hem kurulum akışında hem Gardırop'ta kullanılır.

extension FitPreference {
    var title: LocalizedStringKey {
        switch self {
        case .women: "Kadın"
        case .men: "Erkek"
        case .unisex: "Unisex"
        case .unspecified: "Belirtmek istemiyorum"
        }
    }

    var systemImage: String {
        switch self {
        case .women: "figure.stand.dress"
        case .men: "figure.stand"
        case .unisex: "circle.lefthalf.filled"
        case .unspecified: "minus.circle"
        }
    }
}

struct FitPicker: View {
    @Binding var selection: FitPreference

    var body: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(FitPreference.allCases, id: \.self) { fit in
                Chip(fit.title, systemImage: fit.systemImage, isSelected: selection == fit) {
                    selection = fit
                }
            }
        }
    }
}

/// Katalog öğelerinden (stil, kategori) çoklu seçim.
struct TagCloudPicker: View {
    let items: [CatalogItem]
    @Binding var selection: [String]

    var body: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(items) { item in
                Chip(verbatim: item.name, isSelected: selection.contains(item.id)) {
                    toggle(item.id)
                }
            }
        }
    }

    private func toggle(_ id: String) {
        if let index = selection.firstIndex(of: id) {
            selection.remove(at: index)
        } else {
            selection.append(id)
        }
    }
}

struct ColorSwatchGrid: View {
    @Binding var selection: [String]
    var swatchSize: CGFloat = 46

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 14) {
            ForEach(Catalog.shared.colors) { swatch in
                let isSelected = selection.contains(swatch.id)
                Button {
                    if let index = selection.firstIndex(of: swatch.id) {
                        selection.remove(at: index)
                    } else {
                        selection.append(swatch.id)
                    }
                } label: {
                    VStack(spacing: 6) {
                        Circle()
                            .fill(swatch.color)
                            .frame(width: swatchSize, height: swatchSize)
                            .overlay(Circle().strokeBorder(Palette.ink.opacity(0.1), lineWidth: 1))
                            .overlay {
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: swatchSize * 0.34, weight: .heavy))
                                        .foregroundStyle(swatch.isLight ? Palette.ink : .white)
                                }
                            }
                            .padding(3)
                            .overlay(Circle().strokeBorder(isSelected ? Palette.primary : .clear, lineWidth: 2.5))
                        Text(verbatim: swatch.name)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isSelected ? Palette.ink : Palette.inkSoft)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .buttonStyle(PressScaleStyle())
                .sensoryFeedback(.selection, trigger: isSelected)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

extension ColorSwatch {
    /// Açık renk mi? (üzerindeki işaretin rengini seçmek için)
    var isLight: Bool {
        let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        let r = Double((value >> 16) & 0xFF), g = Double((value >> 8) & 0xFF), b = Double(value & 0xFF)
        return (0.299 * r + 0.587 * g + 0.114 * b) > 170
    }
}
