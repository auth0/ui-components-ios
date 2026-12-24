@testable import Auth0UniversalComponents
import SwiftUI
import Testing

@Suite
@MainActor
struct QRCodeImageTests {

    @Test func aLinkBecomesAnImage() {
        let image = QRCodeImage.make(from: "otpauth://totp/Acme:ada@example.com?secret=JBSWY3DPEHPK3PXP",
                                     foreground: .black, background: .white)

        #expect(image != nil)
    }

    @Test func theSameTextAndColours_giveTheSameCode() throws {
        let renderer = { (text: String) -> Data? in
            let image = QRCodeImage.make(from: text, foreground: .black, background: .white)
            return image.flatMap { ImageRenderer(content: $0.resizable().frame(width: 64, height: 64)).cgImage }
                .flatMap { $0.dataProvider?.data as Data? }
        }

        #expect(renderer("same") == renderer("same"))
        #expect(renderer("same") != renderer("other"))
    }
}

@Suite
struct QRCodeSizeTokenTests {

    private struct OlderSizes: Auth0SizeTokens {
        var buttonHeight: CGFloat { 48 }
        var inputHeight: CGFloat { 60 }
        var size2xlDimen: CGFloat { 48 }
        var size3xlDimen: CGFloat { 56 }
        var containerSizeLargeDimen: CGFloat { 52 }
        var iconSmall: CGFloat { 16 }
        var iconMedium: CGFloat { 24 }
        var iconLarge: CGFloat { 28 }
        var focusRingWidth: CGFloat { 3 }
        var errorRingWidth: CGFloat { 4 }
    }

    @Test func theQrCodeIs150Points_byDefault_andForACustomThemeWrittenBeforeTheToken() {
        #expect(DefaultAuth0SizeTokens().qrCode == 150)
        #expect(OlderSizes().qrCode == 150)
    }

    @Test func anAppCanChangeIt() {
        #expect(DefaultAuth0SizeTokens(qrCode: 180).qrCode == 180)
    }
}
