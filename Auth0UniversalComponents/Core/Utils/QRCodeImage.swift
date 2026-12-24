import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Draws text as a QR code in the colours given. One recipe for every QR code the SDK shows.
enum QRCodeImage {
    /// One context for every code: making one is costly, and the sheet draws on every update.
    private static let context = CIContext()

    /// The code for `text`, or `nil` when it can't be encoded. `M` (about 15% of the modules can be damaged) keeps the
    /// code coarse enough to scan at a small size: it is drawn on a screen, so nothing is going to scratch it.
    static func make(from text: String, foreground: Color, background: Color) -> Image? {
        let generator = CIFilter.qrCodeGenerator()
        generator.correctionLevel = "M"
        generator.message = Data(text.utf8)
        guard let raw = generator.outputImage else { return nil }

        let colouring = CIFilter.falseColor()
        colouring.inputImage = raw
        colouring.color0 = ciColor(foreground)
        colouring.color1 = ciColor(background)
        let coloured = colouring.outputImage ?? raw

        guard let cgImage = Self.context.createCGImage(coloured, from: raw.extent) else { return nil }
        return Image(decorative: cgImage, scale: 1.0)
    }

    private static func ciColor(_ color: Color) -> CIColor {
        #if canImport(UIKit)
        return CIColor(color: UIColor(color))
        #else
        return CIColor(color: NSColor(color)) ?? .black
        #endif
    }
}
