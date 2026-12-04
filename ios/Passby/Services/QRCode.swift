import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

enum QRCode {
    /// CoreImage ile yerel QR üretimi (ağ gerekmez). Modüller opak, zemin şeffaf olur;
    /// böylece istenen renkte boyanabilir.
    static func image(for text: String, scale: CGFloat = 12) -> UIImage? {
        let generator = CIFilter.qrCodeGenerator()
        generator.message = Data(text.utf8)
        generator.correctionLevel = "M"
        let invert = CIFilter.colorInvert()
        invert.inputImage = generator.outputImage
        let mask = CIFilter.maskToAlpha()
        mask.inputImage = invert.outputImage
        guard let output = mask.outputImage?.transformed(by: CGAffineTransform(scaleX: scale, y: scale)),
              let cgImage = CIContext().createCGImage(output, from: output.extent)
        else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

struct QRCodeView: View {
    let text: String
    var foreground: Color = Palette.ink

    var body: some View {
        if let image = QRCode.image(for: text) {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .renderingMode(.template)
                .foregroundStyle(foreground)
                .aspectRatio(1, contentMode: .fit)
                .accessibilityLabel(Text("Kupon QR kodu"))
        }
    }
}
