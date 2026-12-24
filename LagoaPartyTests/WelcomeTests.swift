import Foundation
import Testing
@testable import LagoaParty

/// O sapo das boas-vindas cabe em toda tela deitada e não cobre o título nem o botão.
struct WelcomeTests {
    @Test(arguments: [
        CGSize(width: 667, height: 375), CGSize(width: 852, height: 393), CGSize(width: 956, height: 440),
        CGSize(width: 1024, height: 768), CGSize(width: 1180, height: 820), CGSize(width: 1376, height: 1032),
    ])
    func sapoCabeAoLadoDoTitulo(size: CGSize) {
        let frog = WelcomeLayout(size: size).frogFrame
        #expect(frog.minX >= size.width * WelcomeLayout.textShare)
        #expect(frog.maxX <= size.width)
        #expect(frog.minY >= 0)
        #expect(frog.maxY <= size.height)
    }

    @Test func puloSaiEVoltaParaAFolha() {
        #expect(WelcomeScene.lift(at: nil) == 0)
        #expect(WelcomeScene.lift(at: 0) == 0)
        #expect(WelcomeScene.lift(at: WelcomeScene.hopDuration / 2) > 0.99)
        #expect(WelcomeScene.lift(at: WelcomeScene.hopDuration) == 0)
    }

    @Test func quadroParadoTemOlhosAbertos() {
        #expect(!WelcomeScene.isBlinking(at: WelcomeScene.stillTime))
        #expect(WelcomeScene.isBlinking(at: 3.7))
    }
}
